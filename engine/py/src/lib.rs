//! Python 绑定（模块 `autochess_engine`）：在 Python 里批量模拟，`tools/autochess_tools/sim.py` 通过它调用 Rust 版结算。
//! 由 maturin 构建（`tools/` 里 `uv sync` 时自动编译），接口说明见 `autochess_engine.pyi`。
//!
//! 两种传阵容的方式，结果一样：
//! - `simulate`：字符串 id，`[[角色 id, 装备 id], ...]`，和 `cli/sim.gd` 的输入相同；
//! - `simulate_ids`：卡牌编号的 numpy 数组，大批量时省掉字符串转换的开销。
//!
//! 结算时释放 GIL，多核并行（rayon），结果顺序和输入一致。

mod economy;
mod lobby;
mod search;

use autochess_core::{Deck, MAX_UNITS, Outcome, Pick, VERSION, simulate};
use numpy::ndarray::{Array2, Array3, Array4};
use numpy::{IntoPyArray, PyArray1, PyArray2, PyArray3, PyArray4, PyReadonlyArray3, PyUntypedArrayMethods};
use pyo3::exceptions::PyValueError;
use pyo3::prelude::*;
use rayon::prelude::*;

/// 一场的结果：胜负（1/2 = 该方胜，3 = 平局）、原因（wipe / no_death）、双方幸存单位的战斗力
type Row = (u8, &'static str, Vec<i32>, Vec<i32>);
/// simulate_ids 的结果：winner、reason、p1、p2 四个数组
type Arrays<'py> =
    (Bound<'py, PyArray1<u8>>, Bound<'py, PyArray1<u8>>, Bound<'py, PyArray2<i32>>, Bound<'py, PyArray2<i32>>);

/// 结算引擎：创建时读入卡牌，之后只读，可以在多个线程里同时用
#[pyclass(frozen, module = "autochess_engine")]
struct Engine {
    deck: Deck,
}

#[pymethods]
impl Engine {
    /// cards：卡牌文件（通常是 data/cards.json）；extra_cards：额外卡牌的 JSON 文本（数组，同 id 覆盖原卡）
    #[new]
    #[pyo3(signature = (cards, extra_cards=None))]
    fn new(cards: &str, extra_cards: Option<&str>) -> PyResult<Self> {
        let mut deck = Deck::from_file(cards).map_err(PyValueError::new_err)?;
        if let Some(extra) = extra_cards {
            deck.add_json(extra, true).map_err(PyValueError::new_err)?;
        }
        Ok(Engine { deck })
    }

    /// 全部卡牌的 id，下标就是 simulate_ids 用的编号
    fn ids(&self) -> Vec<String> {
        self.deck.cards().map(|(_, card)| card.id.clone()).collect()
    }

    /// 一张卡的编号
    fn index(&self, id: &str) -> PyResult<u16> {
        self.deck.find(id).ok_or_else(|| PyValueError::new_err(format!("没有这张卡：{id}")))
    }

    /// 一批对局 [(p1, p2), ...]，阵容是 [[角色 id, 装备 id], ...]（装备为空字符串表示不带）；
    /// 返回 [(winner, reason, p1 幸存者的战斗力, p2 幸存者的战斗力), ...]。threads 为 0 时用全部核心
    #[pyo3(signature = (battles, threads=0))]
    fn simulate(&self, py: Python<'_>, battles: Vec<[Vec<[String; 2]>; 2]>, threads: usize) -> PyResult<Vec<Row>> {
        let lineup = |units: &[[String; 2]]| -> Result<Vec<Pick>, String> {
            if units.len() > MAX_UNITS {
                return Err(format!("一方最多 {MAX_UNITS} 个单位，实际 {}", units.len()));
            }
            units.iter().map(|[card, equip]| self.deck.pick(card, equip)).collect()
        };
        let picks = battles
            .iter()
            .enumerate()
            .map(|(i, [p1, p2])| {
                let both = lineup(p1).and_then(|a| Ok((a, lineup(p2)?)));
                both.map_err(|e| format!("第 {} 场：{e}", i + 1))
            })
            .collect::<Result<Vec<_>, _>>()
            .map_err(PyValueError::new_err)?;
        let deck = &self.deck;
        let outcomes = py.detach(|| {
            in_pool(threads, || picks.par_iter().map(|(p1, p2)| simulate(deck, p1, p2)).collect::<Vec<_>>())
        })?;
        Ok(outcomes.iter().map(row).collect())
    }

    /// 按编号传阵容：p1、p2 是 int32 数组，形状 (场数, 位置数, 2)，位置数不超过 7，每格是 [角色编号, 装备编号]；
    /// 角色编号为 -1 的位置跳过（阵容可以短于位置数），装备编号为 -1 表示不带。编号见 ids()、index()。
    /// 返回 (winner, reason, p1, p2)：winner 是 uint8 (场数,)，reason 是 uint8 (场数,)（0 = 全灭，1 = 连续无人阵亡），
    /// p1、p2 是 int32 (场数, 7)，幸存单位的战斗力按队列顺序排在前面，后面补 0（幸存单位的战斗力都大于 0）
    #[pyo3(signature = (p1, p2, threads=0))]
    fn simulate_ids<'py>(
        &self,
        py: Python<'py>,
        p1: PyReadonlyArray3<'py, i32>,
        p2: PyReadonlyArray3<'py, i32>,
        threads: usize,
    ) -> PyResult<Arrays<'py>> {
        let (n, width) = (p1.shape()[0], p1.shape()[1]);
        if p1.shape() != p2.shape() || p1.shape()[2] != 2 || width > MAX_UNITS {
            return Err(PyValueError::new_err(format!(
                "p1、p2 的形状应相同，为 (场数, 位置数 ≤{MAX_UNITS}, 2)，实际 {:?} 和 {:?}",
                p1.shape(),
                p2.shape()
            )));
        }
        let not_contiguous = |_| PyValueError::new_err("数组要连续存放（np.ascontiguousarray）");
        let (a, b) = (p1.as_slice().map_err(not_contiguous)?, p2.as_slice().map_err(not_contiguous)?);
        let deck = &self.deck;
        let outcomes = py
            .detach(|| {
                in_pool(threads, || {
                    (0..n)
                        .into_par_iter()
                        .map(|i| {
                            let lineup = |cells: &[i32]| -> Result<Vec<Pick>, String> {
                                let units = cells.chunks(2).filter(|unit| unit[0] >= 0);
                                units.map(|unit| deck.pick_at(i64::from(unit[0]), i64::from(unit[1]))).collect()
                            };
                            let cells = i * width * 2..(i + 1) * width * 2;
                            let (p1, p2) = (lineup(&a[cells.clone()]), lineup(&b[cells]));
                            Ok(simulate(
                                deck,
                                &p1.map_err(|e| format!("第 {} 场 P1：{e}", i + 1))?,
                                &p2.map_err(|e| format!("第 {} 场 P2：{e}", i + 1))?,
                            ))
                        })
                        .collect::<Result<Vec<Outcome>, String>>()
                })
            })?
            .map_err(PyValueError::new_err)?;
        let mut winner = Vec::with_capacity(n);
        let mut reason = Vec::with_capacity(n);
        let mut strengths = [Array2::<i32>::zeros((n, MAX_UNITS)), Array2::<i32>::zeros((n, MAX_UNITS))];
        for (i, outcome) in outcomes.iter().enumerate() {
            winner.push(outcome.winner);
            reason.push(u8::from(outcome.reason != autochess_core::Reason::Wipe));
            for (side, array) in strengths.iter_mut().enumerate() {
                for (k, unit) in outcome.survivors(side).iter().enumerate() {
                    array[[i, k]] = unit.strength;
                }
            }
        }
        let [s1, s2] = strengths;
        Ok((winner.into_pyarray(py), reason.into_pyarray(py), s1.into_pyarray(py), s2.into_pyarray(py)))
    }
    /// 得分矩阵（试验）：mine 里每套对 theirs 里每套，胜 1、平 0.5、负 0。阵容数组的格式同 simulate_ids
    fn cross<'py>(
        &self,
        py: Python<'py>,
        mine: PyReadonlyArray3<'py, i32>,
        theirs: PyReadonlyArray3<'py, i32>,
    ) -> PyResult<Bound<'py, PyArray2<f64>>> {
        let (a, b) = (self.lineups(&mine)?, self.lineups(&theirs)?);
        let deck = &self.deck;
        let (rows, columns) = (a.len(), b.len());
        let scores = py.detach(|| {
            let other = b.iter().map(|l| search::picks(deck, l)).collect::<Result<Vec<_>, _>>()?;
            let row = |l: &search::Lineup| Ok(search::row(deck, &search::picks(deck, l)?, &other));
            a.par_iter().map(row).collect::<Result<Vec<_>, String>>()
        });
        let flat: Vec<f64> = scores.map_err(PyValueError::new_err)?.into_iter().flatten().collect();
        let matrix = Array2::from_shape_vec((rows, columns), flat).map_err(|e| PyValueError::new_err(e.to_string()))?;
        Ok(matrix.into_pyarray(py))
    }

    /// 财富的矩阵（试验）：mine 里每套对 theirs 里每套打一场，mine 这边得的财富。阵容数组的格式同 simulate_ids
    fn wealth<'py>(
        &self,
        py: Python<'py>,
        mine: PyReadonlyArray3<'py, i32>,
        theirs: PyReadonlyArray3<'py, i32>,
    ) -> PyResult<Bound<'py, PyArray2<f64>>> {
        let (a, b) = (self.lineups(&mine)?, self.lineups(&theirs)?);
        let deck = &self.deck;
        let (rows, columns) = (a.len(), b.len());
        let gold = py.detach(|| {
            let other = b.iter().map(|l| search::picks(deck, l)).collect::<Result<Vec<_>, _>>()?;
            let row = |l: &search::Lineup| Ok(search::earned(deck, &search::picks(deck, l)?, &other));
            a.par_iter().map(row).collect::<Result<Vec<_>, String>>()
        });
        let flat: Vec<f64> = gold.map_err(PyValueError::new_err)?.into_iter().flatten().collect();
        let matrix = Array2::from_shape_vec((rows, columns), flat).map_err(|e| PyValueError::new_err(e.to_string()))?;
        Ok(matrix.into_pyarray(py))
    }

    /// 整局模拟（试验，见 lobby.rs）：量每种 target 打法，把它放进一局，其余玩家按 weights 抽，各打 games 局。
    /// policies 每项是（过渡阵容 [[角色, 装备]]，目标阵容几套，第几回合转向，留多少金币，第几回合起不留，
    /// 第几回合起要升到 2…7 级，凑几回合不到一半就换备选）；points[名次 - 1] 是这个名次的得分。
    /// 返回（打法数, 5）：平均得分、平均名次、进前一半的比例、拿第一的比例、平均打到第几回合
    #[allow(clippy::too_many_arguments)]
    fn rank<'py>(
        &self,
        py: Python<'py>,
        rules: &Rules,
        policies: Vec<PolicyRow>,
        weights: Vec<f64>,
        targets: Vec<usize>,
        games: usize,
        players: usize,
        points: Vec<f64>,
        seed: u64,
    ) -> PyResult<Bound<'py, PyArray2<f64>>> {
        let policies = self.policies(rules, policies)?;
        if weights.len() != policies.len() || targets.iter().any(|&t| t >= weights.len()) || points.len() != players {
            return Err(PyValueError::new_err("weights 要和打法一样多，targets 是打法的编号，points 每个名次一项"));
        }
        if players < 2 || weights.iter().sum::<f64>() <= 0.0 {
            return Err(PyValueError::new_err("至少两个玩家；weights 不能全是 0"));
        }
        let (deck, catalog, market) = (&self.deck, &rules.catalog, &rules.market);
        let found = py.detach(|| {
            lobby::evaluate(deck, catalog, market, &policies, &weights, &targets, games, players, &points, seed)
        });
        let flat: Vec<f64> = found.iter().flatten().copied().collect();
        let matrix =
            Array2::from_shape_vec((found.len(), 5), flat).map_err(|e| PyValueError::new_err(e.to_string()))?;
        Ok(matrix.into_pyarray(py))
    }

    /// 整局模拟（试验）：打 games 局，玩家都按 weights 抽，记下 marks 这几个回合各人的阵容。
    /// 返回（各玩家的 [打法, 名次, 打到第几回合, 有几个回合想要的牌在牌库里一张不剩]，形状（局数, 人数, 4）；
    /// 每局的长短；每局第一个人出局的回合；
    /// 各人各回合档的 [阵容 7×2 格, 等级, 金币, 在凑第几套目标（-1 是过渡阵容）, 到这时为止财富给的金币]，形状（局数, 人数, 档数, 18），出局了的全是 -1）
    #[allow(clippy::too_many_arguments, clippy::type_complexity)]
    fn matches<'py>(
        &self,
        py: Python<'py>,
        rules: &Rules,
        policies: Vec<PolicyRow>,
        weights: Vec<f64>,
        games: usize,
        players: usize,
        marks: Vec<i32>,
        seed: u64,
    ) -> PyResult<(
        Bound<'py, PyArray3<i32>>,
        Bound<'py, PyArray1<i32>>,
        Bound<'py, PyArray1<i32>>,
        Bound<'py, PyArray4<i32>>,
    )> {
        let policies = self.policies(rules, policies)?;
        if weights.len() != policies.len() || players < 2 || weights.iter().sum::<f64>() <= 0.0 {
            return Err(PyValueError::new_err("weights 要和打法一样多、不能全是 0；至少两个玩家"));
        }
        let (deck, catalog, market) = (&self.deck, &rules.catalog, &rules.market);
        let found =
            py.detach(|| lobby::lobbies(deck, catalog, market, &policies, &weights, games, players, &marks, seed));
        let mut seats = Vec::with_capacity(games * players * 4);
        let mut snaps = Vec::with_capacity(games * players * marks.len() * lobby::SNAP);
        for (chosen, game) in &found {
            for (policy, (place, out, starved)) in chosen.iter().zip(&game.seats) {
                seats.extend([*policy as i32, *place as i32, *out, *starved]);
            }
            snaps.extend(&game.snaps);
        }
        let shape = |e: numpy::ndarray::ShapeError| PyValueError::new_err(e.to_string());
        let seats = Array3::from_shape_vec((games, players, 4), seats).map_err(shape)?;
        let snaps = Array4::from_shape_vec((games, players, marks.len(), lobby::SNAP), snaps).map_err(shape)?;
        let rounds: Vec<i32> = found.iter().map(|(_, game)| game.rounds).collect();
        let first: Vec<i32> = found.iter().map(|(_, game)| game.first).collect();
        Ok((seats.into_pyarray(py), rounds.into_pyarray(py), first.into_pyarray(py), snaps.into_pyarray(py)))
    }

    /// 并行爬山（试验，见 search.rs）：starts、opponents 的格式同 simulate_ids；keeps 是各起点必须带的卡（-1 不限）；
    /// star、limit 按卡牌编号给星级和同名上限；options 是（卡位数, 总星上限）。
    /// gold 给了就按金币约束（limit、options、max_equips 不用）：（经济系统, 预算, 各卡的原卡编号, 角色的另一个形态或 -1, 算已有的觉醒牌的最高星级）。
    /// 返回（各起点最后的阵容，摊平成一维、每套 7×2 格、空位 -1；各起点的得分）
    #[allow(clippy::too_many_arguments, clippy::type_complexity)]
    #[pyo3(signature = (starts, keeps, opponents, weights, steps, mutations, seed, chars, equips, star, limit, options, max_equips, gold=None, plain=None))]
    fn climb<'py>(
        &self,
        py: Python<'py>,
        starts: PyReadonlyArray3<'py, i32>,
        keeps: Vec<i32>,
        opponents: PyReadonlyArray3<'py, i32>,
        weights: Vec<f64>,
        steps: usize,
        mutations: usize,
        seed: u64,
        chars: Vec<i32>,
        equips: Vec<i32>,
        star: Vec<i32>,
        limit: Vec<usize>,
        options: Vec<(usize, i32)>,
        max_equips: usize,
        gold: Option<(Bound<'py, Prices>, f64, Vec<i32>, Vec<i32>)>,
        plain: Option<(usize, f64)>,
    ) -> PyResult<(Bound<'py, PyArray1<i32>>, Bound<'py, PyArray1<f64>>)> {
        let (starts, opponents) = (self.lineups(&starts)?, self.lineups(&opponents)?);
        if keeps.len() != starts.len() || weights.len() != opponents.len() {
            return Err(PyValueError::new_err("keeps 要和 starts 一样长，weights 要和 opponents 一样长"));
        }
        let gold = gold.as_ref().map(|(prices, budget, base, twin)| search::Gold {
            economy: &prices.get().economy,
            budget: *budget,
            base: base.clone(),
            twin: twin.clone(),
            plain,
        });
        let space = search::Space { chars, equips, star, limit, options, max_equips, gold };
        let deck = &self.deck;
        let found = py.detach(|| {
            let other = opponents.iter().map(|l| search::picks(deck, l)).collect::<Result<Vec<_>, _>>()?;
            for start in &starts {
                search::picks(deck, start)?;
            }
            Ok::<_, String>(search::climb(deck, &space, &starts, &keeps, &other, &weights, steps, mutations, seed))
        });
        let found = found.map_err(PyValueError::new_err)?;
        let mut cells = vec![-1; found.len() * MAX_UNITS * 2];
        for (k, (lineup, _)) in found.iter().enumerate() {
            for (i, unit) in lineup.iter().enumerate() {
                cells[(k * MAX_UNITS + i) * 2..(k * MAX_UNITS + i) * 2 + 2].copy_from_slice(unit);
            }
        }
        let values: Vec<f64> = found.iter().map(|(_, value)| *value).collect();
        Ok((cells.into_pyarray(py), values.into_pyarray(py)))
    }
}

impl Engine {
    fn policies(&self, rules: &Rules, rows: Vec<PolicyRow>) -> PyResult<Vec<lobby::Policy>> {
        let catalog = &rules.catalog;
        let cards = self.deck.cards().count();
        if catalog.base.len() != cards {
            return Err(PyValueError::new_err("rules 里各卡的信息要和引擎的卡一样多"));
        }
        let good = |lineup: &Vec<[i32; 2]>| {
            lineup.len() <= MAX_UNITS
                && lineup.iter().all(|&[c, e]| {
                    (0..cards as i32).contains(&c)
                        && catalog.kind[c as usize] == 0
                        && (e == -1 || (0..cards as i32).contains(&e) && catalog.kind[e as usize] == 1)
                })
        };
        rows.into_iter()
            .map(|(early, targets, switch, reserve, allin, levels, patience)| {
                if !good(&early) || !targets.iter().all(good) {
                    return Err(PyValueError::new_err(format!("阵容最多 {MAX_UNITS} 个 [角色, 装备]，装备没有是 -1")));
                }
                Ok(lobby::Policy { early, targets, switch, reserve, allin, levels, patience })
            })
            .collect()
    }

    /// 阵容数组（形状 (套数, 位置数 ≤7, 2)，角色 -1 的位置跳过）拆成一套一套
    fn lineups(&self, array: &PyReadonlyArray3<'_, i32>) -> PyResult<Vec<search::Lineup>> {
        let width = array.shape()[1];
        if array.shape()[2] != 2 || width > MAX_UNITS {
            return Err(PyValueError::new_err(format!("阵容数组的形状应为 (套数, 位置数 ≤{MAX_UNITS}, 2)")));
        }
        let cells = array.as_slice().map_err(|_| PyValueError::new_err("数组要连续存放（np.ascontiguousarray）"))?;
        let lineup = |row: &[i32]| row.chunks(2).filter(|u| u[0] >= 0).map(|u| [u[0], u[1]]).collect();
        Ok(if width == 0 { Vec::new() } else { cells.chunks(width * 2).map(lineup).collect() })
    }
}

/// threads 为 0 时用全局的线程池（全部核心），否则临时建一个这么多线程的池
fn in_pool<T: Send>(threads: usize, work: impl FnOnce() -> T + Send) -> PyResult<T> {
    if threads == 0 {
        return Ok(work());
    }
    let pool = rayon::ThreadPoolBuilder::new().num_threads(threads).build();
    Ok(pool.map_err(|e| PyValueError::new_err(e.to_string()))?.install(work))
}

fn row(outcome: &Outcome) -> Row {
    let strengths = |side: usize| outcome.survivors(side).iter().map(|u| u.strength).collect();
    (outcome.winner, outcome.reason.id(), strengths(0), strengths(1))
}

/// 一种打法（见 lobby.rs 的 Policy）：（过渡阵容，目标阵容几套，第几回合转向，留多少金币，第几回合起不留，
/// 第几回合起要升到 2…7 级，凑几回合不到一半就换备选）
type PolicyRow = (Vec<[i32; 2]>, Vec<Vec<[i32; 2]>>, i32, i32, i32, [i32; 6], i32);

/// 整局模拟的规则（试验，见 lobby.rs）：经济表里的数和各卡的信息
#[pyclass(frozen, module = "autochess_engine")]
struct Rules {
    market: lobby::Market,
    catalog: lobby::Catalog,
}

#[pymethods]
impl Rules {
    /// 经济的数同 economy.model.Economy 的同名字段（streaks 是 [连胜, 连败]）；bench 是备战席的格数；
    /// kind、star、base、twin、usable、special、wealth 按卡牌编号给：类型（0 角色 / 1 装备）、星级、原卡的编号、
    /// 原卡的觉醒版（没有是 -1）、会不会进商店、有没有特殊技能、是不是财富牌
    #[new]
    #[allow(clippy::too_many_arguments)]
    fn new(
        odds: Vec<[f64; 5]>,
        slots: Vec<usize>,
        xp: Vec<i32>,
        copies: [[i32; 5]; 2],
        shop: [usize; 2],
        round_xp: i32,
        round_gold: i32,
        start_gold: i32,
        refresh: i32,
        sell: i32,
        interest: Vec<(i32, i32)>,
        auctions: Vec<(i32, usize, usize)>,
        talents: Vec<i32>,
        talent_sets: Vec<(f64, Vec<i32>)>,
        life: f64,
        damage: [f64; 3],
        win_gold: i32,
        streaks: [Vec<i32>; 2],
        bench: usize,
        max_round: i32,
        kind: Vec<usize>,
        star: Vec<usize>,
        base: Vec<usize>,
        twin: Vec<i32>,
        usable: Vec<bool>,
        special: Vec<bool>,
        wealth: Vec<bool>,
    ) -> PyResult<Self> {
        let cards = kind.len();
        if odds.len() != 7 || slots.len() != 7 || xp.len() != 6 {
            return Err(PyValueError::new_err("odds、slots 要 7 级，xp 要 6 项"));
        }
        if [star.len(), base.len(), twin.len(), usable.len(), special.len(), wealth.len()] != [cards; 6]
            || kind.iter().any(|&k| k > 1)
            || star.iter().any(|&s| !(1..=5).contains(&s))
            || base.iter().any(|&b| b >= cards)
            || twin.iter().any(|&t| t < -1 || t >= cards as i32)
        {
            return Err(PyValueError::new_err("各卡的信息要一样长，类型 0 / 1，星级 1–5，编号在范围内"));
        }
        if talent_sets.iter().any(|(_, gold)| gold.len() != talents.len()) {
            return Err(PyValueError::new_err("每种天赋组合要和拿天赋的回合一样多"));
        }
        let market = lobby::Market {
            odds,
            slots,
            xp,
            copies,
            shop,
            round_xp,
            round_gold,
            start_gold,
            refresh,
            sell,
            interest,
            auctions,
            talents,
            talent_sets,
            life,
            damage,
            win_gold,
            streaks,
            bench,
            max_round,
        };
        Ok(Rules { market, catalog: lobby::Catalog { kind, star, base, twin, usable, special, wealth } })
    }
}

/// 经济系统（试验，见 economy.rs）：算凑齐一套阵容的期望花费，和 tools 里 economy.model.Plan 的口径相同
#[pyclass(frozen, module = "autochess_engine")]
struct Prices {
    economy: economy::Economy,
}

#[pymethods]
impl Prices {
    /// odds[等级-1][星级-1]；slots 各等级的卡位；xp 升到下一级的经验；kinds、copies 是 [角色, 装备] 各星级的种类数、张数；
    /// shop 是商店里 [角色格, 装备格] 的个数
    #[new]
    fn new(
        odds: Vec<[f64; 5]>,
        slots: Vec<usize>,
        xp: Vec<f64>,
        kinds: [[f64; 5]; 2],
        copies: [[f64; 5]; 2],
        shop: [usize; 2],
        refresh: f64,
    ) -> PyResult<Self> {
        let economy = economy::Economy::new(odds, slots, xp, kinds, copies, shop, refresh);
        Ok(Prices { economy: economy.map_err(PyValueError::new_err)? })
    }

    /// 一批阵容的期望花费（含买卡）。每套是（要的卡 [(类型 0 角色 / 1 装备, 星级, 张数), ...]，上阵人数）；凑不齐是 inf
    fn costs(&self, py: Python<'_>, lineups: Vec<(Vec<economy::Want>, usize)>) -> Vec<f64> {
        let economy = &self.economy;
        py.detach(|| lineups.par_iter().map(|(wants, units)| economy.cost(wants, *units)).collect())
    }
}

#[pymodule]
fn autochess_engine(m: &Bound<'_, PyModule>) -> PyResult<()> {
    m.add_class::<Engine>()?;
    m.add_class::<Prices>()?;
    m.add_class::<Rules>()?;
    // 和 BattleSim.VERSION 相同
    m.add("VERSION", VERSION)?;
    Ok(())
}
