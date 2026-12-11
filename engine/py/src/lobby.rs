//! 整局模拟（试验）：几个玩家各按一种打法，照经济系统的规则逐回合发钱、刷商店、买牌、升级，
//! 每回合随机配对打一场、扣生命、淘汰，得到名次。计划见 docs/plans/archive/route-sim.md。
//!
//! 规则（数字都由调用方从经济表读来）：
//! - 牌库几个人共用：手里的、商店里摆着的都不在牌库里，卖掉、刷新掉、出局后回到牌库；
//! - 商店每格先按等级的概率定星级，再从牌库里这个星级剩下的牌里均匀抽一张（这个星级抽空了就是空格）；
//! - 三张同名角色自动合成觉醒版；备战席放不下的卖掉；
//! - 每回合：天赋（直接给金币）、拍卖（缺这种牌就按卡价拿一张）→ 各人按打法行动 → 配对战斗 → 发金币、利息、经验，免费刷新；
//! - 战斗：活着的玩家随机两两配对，奇数时一人打镜像（另一个活着的玩家此刻的阵容，镜像输了不掉血）；
//!   输的一方扣"回合数 × 倍数 + 固定值 + 对方存活的角色数 × 每个"，平局双方各扣前两项。
//!
//! 打法是一组参数（`Policy`），怎么执行见 `Seat::act`。

use autochess_core::{CardIdx, Deck, MAX_UNITS, Pick, simulate};
use rayon::prelude::*;

use crate::search::Rng;

const MAX_LEVEL: usize = 7;
const STARS: usize = 5;
/// 记录阵容时每个玩家每个回合档占几格：阵容 MAX_UNITS × 2，再加等级、金币、在凑第几套目标、到这时为止财富给的金币
pub const SNAP: usize = MAX_UNITS * 2 + 4;

pub struct Market {
    /// odds[等级-1][星级-1]
    pub odds: Vec<[f64; STARS]>,
    /// 各等级的上阵人数上限
    pub slots: Vec<usize>,
    /// xp[等级-1]：升到下一级要的经验
    pub xp: Vec<i32>,
    /// 各星级每种牌的张数：[角色, 装备]
    pub copies: [[i32; STARS]; 2],
    /// 商店里的格子数：[角色, 装备]
    pub shop: [usize; 2],
    pub round_xp: i32,
    pub round_gold: i32,
    pub start_gold: i32,
    pub refresh: i32,
    pub sell: i32,
    /// 利息：（手里的金币达到多少, 多给几个），从低到高
    pub interest: Vec<(i32, i32)>,
    /// 拍卖：（第几回合, 类型 0 角色 / 1 装备, 星级）
    pub auctions: Vec<(i32, usize, usize)>,
    /// 拿天赋的回合，和各种天赋组合（概率, 各次给的金币）
    pub talents: Vec<i32>,
    pub talent_sets: Vec<(f64, Vec<i32>)>,
    pub life: f64,
    /// 输一场扣的生命：[回合数的倍数, 固定值, 对方每个存活角色]
    pub damage: [f64; 3],
    pub win_gold: i32,
    /// 连胜、连败到第几场额外给的金币，场数超出的按最后一格
    pub streaks: [Vec<i32>; 2],
    /// 备战席的格数
    pub bench: usize,
    /// 到这个回合还没打完就按生命值排名次
    pub max_round: i32,
}

impl Market {
    fn interest_on(&self, gold: i32) -> i32 {
        self.interest.iter().filter(|(least, _)| gold >= *least).map(|(_, amount)| *amount).max().unwrap_or(0)
    }

    fn battle_gold(&self, won: bool, run: usize) -> i32 {
        let table = &self.streaks[usize::from(!won)];
        let streak = if table.is_empty() { 0 } else { table[run.min(table.len()) - 1] };
        streak + if won { self.win_gold } else { 0 }
    }
}

/// 各卡的信息，下标是卡牌编号
pub struct Catalog {
    /// 0 角色 / 1 装备
    pub kind: Vec<usize>,
    pub star: Vec<usize>,
    /// 原卡的编号（普通卡是它自己）
    pub base: Vec<usize>,
    /// 原卡的觉醒版，没有是 -1
    pub twin: Vec<i32>,
    /// 会不会出现在商店里
    pub usable: Vec<bool>,
    /// 有没有特殊技能（装备带着的话会盖掉角色的）
    pub special: Vec<bool>,
    /// 是不是财富牌
    pub wealth: Vec<bool>,
}

type Lineup = Vec<[i32; 2]>;

/// 一种打法
pub struct Policy {
    /// 前期的过渡阵容（位置从前到后）
    pub early: Lineup,
    /// 目标阵容：第一套是主目标，后面是备选
    pub targets: Vec<Lineup>,
    /// 第几回合起转向目标阵容
    pub switch: i32,
    /// 手里留多少金币不动
    pub reserve: i32,
    /// 第几回合起一个都不留
    pub allin: i32,
    /// levels[k]：第几回合起要升到 k + 2 级（花金币买经验）
    pub levels: [i32; MAX_LEVEL - 1],
    /// 转向一套目标之后过这么多回合，凑到的还不到一半就换下一套备选
    pub patience: i32,
}

/// 一套阵容要的牌：need[原卡编号] 是张数（觉醒的算三张）
fn needs(catalog: &Catalog, lineup: &Lineup) -> Vec<u8> {
    let mut need = vec![0u8; catalog.base.len()];
    for &[c, e] in lineup {
        let base = catalog.base[c as usize];
        need[base] += if base == c as usize { 1 } else { 3 };
        if e >= 0 {
            need[e as usize] += 1;
        }
    }
    need
}

/// 牌库：remaining[原卡编号] 还剩几张；groups[类型][星级-1] 是这一格里有哪些牌
struct Pool {
    remaining: Vec<i32>,
    groups: [[Vec<usize>; STARS]; 2],
}

impl Pool {
    fn new(catalog: &Catalog, market: &Market) -> Pool {
        let mut pool = Pool { remaining: vec![0; catalog.base.len()], groups: Default::default() };
        for k in 0..catalog.base.len() {
            if catalog.base[k] == k && catalog.usable[k] {
                let (kind, star) = (catalog.kind[k], catalog.star[k]);
                pool.remaining[k] = market.copies[kind][star - 1];
                pool.groups[kind][star - 1].push(k);
            }
        }
        pool
    }

    /// 从一格里均匀抽一张，抽空了没有
    fn draw(&mut self, kind: usize, star: usize, rng: &mut Rng) -> Option<usize> {
        let group = &self.groups[kind][star - 1];
        let total: i32 = group.iter().map(|&k| self.remaining[k]).sum();
        if total <= 0 {
            return None;
        }
        let mut pick = rng.below(total as usize) as i32;
        for &k in group {
            pick -= self.remaining[k];
            if pick < 0 {
                self.remaining[k] -= 1;
                return Some(k);
            }
        }
        None
    }
}

struct Seat<'a> {
    policy: &'a Policy,
    gold: i32,
    xp: i32,
    level: usize,
    life: f64,
    /// 连续赢（输）了几场，和上一场的结果（平局是 None）
    run: usize,
    won: Option<bool>,
    /// 出局的回合，0 是还活着
    out: i32,
    /// 手里的牌：have[原卡编号] 是普通版的张数，awake 是觉醒版的张数
    have: Vec<u8>,
    awake: Vec<u8>,
    shop: Vec<usize>,
    /// 商店里有想要但买不起的牌：锁住不刷新
    locked: bool,
    /// 在凑第几套目标，None 是还在用过渡阵容
    goal: Option<usize>,
    since: i32,
    need: Vec<u8>,
    /// need 里不是 0 的那些牌
    wants: Vec<usize>,
    /// 转向之前顺手买的：主目标要的牌
    later: Vec<u8>,
    field: Vec<Pick>,
    /// 手里的牌或等级变了，阵容要重排；benched 是上次排完备战席上有几张
    dirty: bool,
    benched: usize,
    /// 有几个回合想要的牌在牌库里一张都不剩
    starved: i32,
    /// 财富一共给了多少金币
    earned: i32,
}

impl<'a> Seat<'a> {
    fn new(policy: &'a Policy, catalog: &Catalog, market: &Market) -> Seat<'a> {
        let cards = catalog.base.len();
        Seat {
            policy,
            gold: market.start_gold,
            xp: 0,
            level: 1,
            life: market.life,
            run: 0,
            won: None,
            out: 0,
            have: vec![0; cards],
            awake: vec![0; cards],
            shop: Vec::new(),
            locked: false,
            goal: None,
            since: 0,
            need: Vec::new(),
            wants: Vec::new(),
            later: policy.targets.first().map_or_else(|| vec![0; cards], |t| needs(catalog, t)),
            field: Vec::new(),
            dirty: true,
            benched: 0,
            starved: 0,
            earned: 0,
        }
        .aimed(needs(catalog, &policy.early))
    }

    fn aimed(mut self, need: Vec<u8>) -> Self {
        self.aim(need);
        self
    }

    /// 改凑另一套阵容
    fn aim(&mut self, need: Vec<u8>) {
        self.wants = (0..need.len()).filter(|&k| need[k] > 0).collect();
        self.need = need;
        self.dirty = true;
    }

    fn plan(&self) -> &'a Lineup {
        self.goal.map_or(&self.policy.early, |g| &self.policy.targets[g])
    }

    fn owned(&self, base: usize) -> u8 {
        self.have[base] + 3 * self.awake[base]
    }

    fn missing(&self, base: usize) -> bool {
        self.owned(base) < self.need[base]
    }

    fn complete(&self) -> bool {
        self.wants.iter().all(|&k| !self.missing(k))
    }

    /// 凑到了目标的几成（按张数）
    fn progress(&self) -> f64 {
        let (mut got, mut all) = (0u32, 0u32);
        for &k in &self.wants {
            all += u32::from(self.need[k]);
            got += u32::from(self.owned(k).min(self.need[k]));
        }
        if all == 0 { 1.0 } else { f64::from(got) / f64::from(all) }
    }

    fn refresh(&mut self, pool: &mut Pool, market: &Market, rng: &mut Rng) {
        for k in self.shop.drain(..) {
            pool.remaining[k] += 1;
        }
        let odds = &market.odds[self.level - 1];
        for (kind, &slots) in market.shop.iter().enumerate() {
            for _ in 0..slots {
                let mut x = rng.unit();
                let mut star = STARS;
                for (s, chance) in odds.iter().enumerate() {
                    x -= chance;
                    if x < 0.0 {
                        star = s + 1;
                        break;
                    }
                }
                if let Some(k) = pool.draw(kind, star, rng) {
                    self.shop.push(k);
                }
            }
        }
        self.locked = false;
    }

    fn gain(&mut self, amount: i32, market: &Market) {
        self.xp += amount;
        while self.level < MAX_LEVEL && self.xp >= market.xp[self.level - 1] {
            self.xp -= market.xp[self.level - 1];
            self.level += 1;
            self.dirty = true;
        }
    }

    /// 拿到一张牌（已经从牌库或商店里拿出来了）；三张同名角色合成觉醒版
    fn take(&mut self, base: usize, catalog: &Catalog) {
        self.have[base] += 1;
        self.dirty = true;
        if self.have[base] >= 3 && catalog.kind[base] == 0 && catalog.twin[base] >= 0 {
            self.have[base] -= 3;
            self.awake[base] += 1;
        }
    }

    /// 一张牌值多少（挑谁上场、谁先卖用）：星级，觉醒的算三倍
    fn worth(catalog: &Catalog, base: usize, awake: bool) -> usize {
        catalog.star[base] * if awake { 3 } else { 1 }
    }

    /// 排阵容：照现在这套计划的位置，有哪张上哪张（要觉醒版而只有普通版就上普通版，反过来也行），
    /// 装备照计划带；位置没满就用手里别的角色从贵到便宜补在后面，多出来的装备从前到后给没带装备的
    /// （多出来的财富装备只给没有特殊技能的角色，免得盖掉人家的特殊技能）。
    /// 返回备战席上还有几张（没上场的角色和没人带的装备）
    fn arrange(&mut self, catalog: &Catalog, market: &Market) -> usize {
        if !self.dirty {
            return self.benched;
        }
        let slots = market.slots[self.level - 1].min(MAX_UNITS);
        let (mut have, mut awake) = (self.have.clone(), self.awake.clone());
        let mut field: Vec<(usize, bool, Option<usize>)> = Vec::with_capacity(slots);
        for &[c, e] in self.plan() {
            if field.len() >= slots {
                break;
            }
            let base = catalog.base[c as usize];
            let wants_awake = base != c as usize;
            let form =
                [wants_awake, !wants_awake].into_iter().find(|&a| if a { awake[base] > 0 } else { have[base] > 0 });
            let Some(form) = form else { continue };
            if form {
                awake[base] -= 1;
            } else {
                have[base] -= 1;
            }
            let equip = (e >= 0 && have[e as usize] > 0).then(|| {
                have[e as usize] -= 1;
                e as usize
            });
            field.push((base, form, equip));
        }
        let mut spare: Vec<(usize, bool)> = Vec::new();
        let mut gear: Vec<usize> = Vec::new();
        for k in 0..have.len() {
            if catalog.kind[k] == 1 {
                gear.extend(std::iter::repeat_n(k, usize::from(have[k])));
            } else {
                spare.extend(std::iter::repeat_n((k, false), usize::from(have[k])));
                spare.extend(std::iter::repeat_n((k, true), usize::from(awake[k])));
            }
        }
        spare.sort_by_key(|&(k, a)| std::cmp::Reverse(Self::worth(catalog, k, a)));
        gear.sort_by_key(|&k| std::cmp::Reverse(catalog.star[k]));
        let mut spare = spare.into_iter();
        while field.len() < slots {
            let Some((k, a)) = spare.next() else { break };
            field.push((k, a, None));
        }
        let mut left = 0;
        for e in gear {
            let host =
                field.iter_mut().find(|unit| unit.2.is_none() && !(catalog.wealth[e] && catalog.special[unit.0]));
            match host {
                Some(unit) => unit.2 = Some(e),
                None => left += 1,
            }
        }
        self.field = field
            .iter()
            .map(|&(k, a, e)| Pick {
                card: if a { catalog.twin[k] as CardIdx } else { k as CardIdx },
                equip: e.map(|e| e as CardIdx),
            })
            .collect();
        self.dirty = false;
        self.benched = spare.count() + left;
        self.benched
    }

    /// 备战席放不下时卖掉最不值钱的、计划里用不上的牌（没有用不上的就卖以后才用的，再没有就卖计划里的）
    fn tidy(&mut self, pool: &mut Pool, catalog: &Catalog, market: &Market) {
        while self.arrange(catalog, market) > market.bench {
            let fielded = |k: usize, a: bool| {
                self.field.iter().any(|p| {
                    p.equip == Some(k as CardIdx) || p.card as usize == if a { catalog.twin[k] as usize } else { k }
                })
            };
            let mut worst: Option<(usize, usize, bool)> = None; // (排序用的分, 原卡, 是不是觉醒版)
            for k in 0..self.have.len() {
                for (a, count) in [(false, self.have[k]), (true, self.awake[k])] {
                    if count == 0 {
                        continue;
                    }
                    let wanted = usize::from(self.owned(k) <= self.need[k]) * 2
                        + usize::from(self.goal.is_none() && self.owned(k) <= self.later[k]);
                    let score = wanted * 1000 + usize::from(fielded(k, a)) * 100 + Self::worth(catalog, k, a);
                    if worst.is_none_or(|(s, _, _)| score < s) {
                        worst = Some((score, k, a));
                    }
                }
            }
            let Some((_, k, a)) = worst else { break };
            if a {
                self.awake[k] -= 1;
            } else {
                self.have[k] -= 1;
            }
            self.dirty = true;
            let copies = if a { 3 } else { 1 };
            pool.remaining[k] += copies;
            self.gold += market.sell * copies;
        }
    }

    /// 买商店里第 at 格
    fn buy(&mut self, at: usize, catalog: &Catalog) {
        let k = self.shop.swap_remove(at);
        self.gold -= catalog.star[k] as i32;
        self.take(k, catalog);
    }

    /// 这一回合的行动：
    /// 1. 到了转向的回合就改凑目标阵容；凑了几回合还不到一半就换备选；
    /// 2. 商店里计划要的牌有钱就买（买不起就锁住商店等下回合）；钱比要留的多时，顺手买以后要的牌，位置没满就买最贵的角色先顶上；
    /// 3. 没到该到的等级就买经验；计划没凑齐就刷新（现在的等级刷不出还缺的牌就先升级）；都凑齐了多的钱也拿去升级；
    ///    手里的钱不超过要留的数就停。
    fn act(&mut self, turn: i32, pool: &mut Pool, catalog: &Catalog, market: &Market, rng: &mut Rng) {
        let policy = self.policy;
        let next = match self.goal {
            None if turn >= policy.switch && !policy.targets.is_empty() => Some(0),
            Some(g)
                if turn - self.since >= policy.patience && self.progress() < 0.5 && g + 1 < policy.targets.len() =>
            {
                Some(g + 1)
            }
            _ => None,
        };
        if let Some(g) = next {
            self.goal = Some(g);
            self.since = turn;
            self.aim(needs(catalog, &policy.targets[g]));
        }
        if self.wants.iter().any(|&k| self.missing(k) && pool.remaining[k] == 0 && !self.shop.contains(&k)) {
            self.starved += 1;
        }
        let reserve = if turn >= policy.allin { 0 } else { policy.reserve };
        let due = 1 + policy.levels.iter().take_while(|&&at| at <= turn).count();
        for _ in 0..500 {
            let mut blocked = false;
            let mut at = 0;
            while at < self.shop.len() {
                let k = self.shop[at];
                if !self.missing(k) {
                    at += 1;
                } else if self.gold >= catalog.star[k] as i32 {
                    self.buy(at, catalog);
                } else {
                    blocked = true;
                    at += 1;
                }
            }
            let mut room = market.bench as i32 - self.arrange(catalog, market) as i32;
            let slots = market.slots[self.level - 1].min(MAX_UNITS);
            let mut at = 0;
            while at < self.shop.len() && room > 0 {
                let k = self.shop[at];
                let price = catalog.star[k] as i32;
                let later = self.goal.is_none() && self.owned(k) < self.later[k];
                let filler = catalog.kind[k] == 0 && self.field.len() < slots;
                if (later || filler) && self.gold - price >= reserve {
                    self.buy(at, catalog);
                    room = market.bench as i32 - self.arrange(catalog, market) as i32;
                } else {
                    at += 1;
                }
            }
            self.tidy(pool, catalog, market);
            if blocked {
                self.locked = true;
                break;
            }
            let free = self.gold - reserve;
            let complete = self.complete();
            // 现在的等级刷不出还缺的牌（概率是 0）：不刷新，先升级
            let odds = &market.odds[self.level - 1];
            let reachable = self.wants.iter().any(|&k| self.missing(k) && odds[catalog.star[k] - 1] > 0.0);
            if self.level < MAX_LEVEL && (self.level < due || complete || !reachable) {
                if free <= 0 {
                    break;
                }
                let wait = market.xp[self.level - 1] - self.xp;
                let pay = free.min(wait);
                self.gold -= pay;
                self.gain(pay, market);
                if pay < wait {
                    break;
                }
            } else if reachable && free >= market.refresh {
                self.gold -= market.refresh;
                self.refresh(pool, market, rng);
            } else {
                break;
            }
        }
        self.tidy(pool, catalog, market);
    }

    /// 出局：手里的牌和商店里的牌都回到牌库
    fn leave(&mut self, pool: &mut Pool) {
        for k in 0..self.have.len() {
            pool.remaining[k] += i32::from(self.owned(k));
            self.have[k] = 0;
            self.awake[k] = 0;
        }
        for k in self.shop.drain(..) {
            pool.remaining[k] += 1;
        }
    }
}

/// 一局的结果
pub struct Game {
    /// 各玩家的（名次，从 1 起；打到第几回合；有几个回合想要的牌在牌库里一张都不剩）
    pub seats: Vec<(usize, i32, i32)>,
    pub rounds: i32,
    /// 第一个人出局的回合
    pub first: i32,
    /// 各玩家在各回合档的阵容（见 `SNAP`，摊平；出局了的全是 -1），不记录时是空的
    pub snaps: Vec<i32>,
}

pub fn play(
    deck: &Deck,
    catalog: &Catalog,
    market: &Market,
    policies: &[&Policy],
    marks: &[i32],
    rng: &mut Rng,
) -> Game {
    let players = policies.len();
    let [multiple, fixed, each] = market.damage;
    let mut pool = Pool::new(catalog, market);
    let mut seats: Vec<Seat> = policies.iter().map(|p| Seat::new(p, catalog, market)).collect();
    let mut snaps = vec![-1; players * marks.len() * SNAP];
    let talent = {
        let mut x = rng.unit() * market.talent_sets.iter().map(|(chance, _)| chance).sum::<f64>();
        market.talent_sets.iter().find(|(chance, _)| {
            x -= chance;
            x < 0.0
        })
    }
    .or(market.talent_sets.last());
    for seat in &mut seats {
        seat.refresh(&mut pool, market, rng);
    }
    let mut order: Vec<usize> = Vec::with_capacity(players);
    let mut turn = 1;
    while turn <= market.max_round {
        let mut alive: Vec<usize> = (0..players).filter(|&p| seats[p].out == 0).collect();
        if alive.len() <= 1 {
            break;
        }
        for i in (1..alive.len()).rev() {
            alive.swap(i, rng.below(i + 1));
        }
        for &p in &alive {
            let seat = &mut seats[p];
            if let (Some((_, gold)), Some(i)) = (talent, market.talents.iter().position(|&t| t == turn)) {
                seat.gold += gold[i];
            }
            for &(when, kind, star) in &market.auctions {
                let wanted = seat.wants.iter().copied().find(|&k| {
                    catalog.kind[k] == kind && catalog.star[k] == star && seat.missing(k) && pool.remaining[k] > 0
                });
                if let Some(k) = wanted
                    && when == turn
                    && seat.gold >= star as i32
                {
                    seat.gold -= star as i32;
                    pool.remaining[k] -= 1;
                    seat.take(k, catalog);
                }
            }
            seat.act(turn, &mut pool, catalog, market, rng);
        }
        for (m, _) in marks.iter().enumerate().filter(|(_, mark)| **mark == turn) {
            for &p in &alive {
                let seat = &seats[p];
                let cells = &mut snaps[(p * marks.len() + m) * SNAP..][..SNAP];
                for (k, pick) in seat.field.iter().enumerate() {
                    cells[k * 2] = i32::from(pick.card);
                    cells[k * 2 + 1] = pick.equip.map_or(-1, i32::from);
                }
                cells[MAX_UNITS * 2] = seat.level as i32;
                cells[MAX_UNITS * 2 + 1] = seat.gold;
                cells[MAX_UNITS * 2 + 2] = seat.goal.map_or(-1, |g| g as i32);
                cells[MAX_UNITS * 2 + 3] = seat.earned;
            }
        }
        // （一方, 另一方, 另一方是不是真人：镜像不掉血、不记输赢）
        let mut pairs: Vec<(usize, usize, bool)> =
            alive.as_chunks::<2>().0.iter().map(|c| (c[0], c[1], true)).collect();
        if alive.len() % 2 == 1 {
            pairs.push((alive[alive.len() - 1], alive[rng.below(alive.len() - 1)], false));
        }
        let base = multiple * f64::from(turn) + fixed;
        let mut fallen: Vec<usize> = Vec::new();
        for (a, b, real) in pairs {
            let (mine, theirs) = (&seats[a].field, &seats[b].field);
            // 一方没有人上场直接算输（这时不结算，也就没有财富）
            let (side, survivors, wealth) = match (mine.is_empty(), theirs.is_empty()) {
                (true, true) => (None, 0, [0; 2]),
                (true, false) => (Some(1), theirs.len(), [0; 2]),
                (false, true) => (Some(0), mine.len(), [0; 2]),
                (false, false) => {
                    let outcome = simulate(deck, mine, theirs);
                    match outcome.winner {
                        1 => (Some(0), outcome.survivors(0).len(), outcome.wealth),
                        2 => (Some(1), outcome.survivors(1).len(), outcome.wealth),
                        _ => (None, 0, outcome.wealth),
                    }
                }
            };
            for (me, which, counts) in [(a, 0, true), (b, 1, real)] {
                if !counts {
                    continue;
                }
                let seat = &mut seats[me];
                seat.gold += wealth[which];
                seat.earned += wealth[which];
                let result = side.map(|s| s == which);
                if result != Some(true) {
                    seat.life -= base + if side.is_some() { each * survivors as f64 } else { 0.0 };
                    if seat.life <= 0.0 {
                        fallen.push(me);
                    }
                }
                seat.run =
                    if result.is_some() && result == seat.won { seat.run + 1 } else { usize::from(result.is_some()) };
                seat.won = result;
                if let Some(won) = result {
                    seat.gold += market.battle_gold(won, seat.run);
                }
            }
        }
        // 同一回合出局的，剩的生命多的排前面
        fallen.sort_by(|&x, &y| seats[x].life.total_cmp(&seats[y].life));
        for p in fallen {
            seats[p].out = turn;
            seats[p].leave(&mut pool);
            order.push(p);
        }
        for seat in seats.iter_mut().filter(|seat| seat.out == 0) {
            seat.gold += market.round_gold + market.interest_on(seat.gold);
            seat.gain(market.round_xp, market);
            if !seat.locked {
                seat.refresh(&mut pool, market, rng);
            }
        }
        turn += 1;
    }
    let mut rest: Vec<usize> = (0..players).filter(|&p| seats[p].out == 0).collect();
    rest.sort_by(|&x, &y| seats[x].life.total_cmp(&seats[y].life));
    let ended = if rest.len() <= 1 { turn - 1 } else { market.max_round };
    let first = seats.iter().map(|seat| seat.out).filter(|&o| o > 0).min().unwrap_or(ended);
    order.extend(rest);
    let mut places = vec![(0usize, 0i32, 0i32); players];
    for (k, &p) in order.iter().enumerate() {
        places[p] = (players - k, if seats[p].out > 0 { seats[p].out } else { ended }, seats[p].starved);
    }
    Game { seats: places, rounds: ended, first, snaps }
}

/// 按权重抽
struct Sampler(Vec<f64>);

impl Sampler {
    fn new(weights: &[f64]) -> Self {
        let mut total = 0.0;
        Sampler(
            weights
                .iter()
                .map(|w| {
                    total += w;
                    total
                })
                .collect(),
        )
    }

    fn pick(&self, rng: &mut Rng) -> usize {
        let x = rng.unit() * self.0[self.0.len() - 1];
        self.0.partition_point(|&c| c <= x).min(self.0.len() - 1)
    }
}

/// 量每种 target 打法：把它放进一局，其余玩家按 weights 抽，打 games 局。
/// 返回各打法的 [平均得分, 平均名次, 进前一半的比例, 拿第一的比例, 平均打到第几回合]；points[名次 - 1] 是这个名次的得分
#[allow(clippy::too_many_arguments)]
pub fn evaluate(
    deck: &Deck,
    catalog: &Catalog,
    market: &Market,
    policies: &[Policy],
    weights: &[f64],
    targets: &[usize],
    games: usize,
    players: usize,
    points: &[f64],
    seed: u64,
) -> Vec<[f64; 5]> {
    let sampler = Sampler::new(weights);
    targets
        .par_iter()
        .enumerate()
        .map(|(k, &target)| {
            let mut rng = Rng(seed ^ (k as u64).wrapping_mul(0xD6E8_FEB8_6659_FD93));
            let mut sum = [0.0; 5];
            let mut seats = vec![&policies[target]; players];
            for _ in 0..games {
                for seat in seats.iter_mut().skip(1) {
                    *seat = &policies[sampler.pick(&mut rng)];
                }
                let (place, out, _) = play(deck, catalog, market, &seats, &[], &mut rng).seats[0];
                sum[0] += points[place - 1];
                sum[1] += place as f64;
                sum[2] += f64::from(u8::from(place * 2 <= players));
                sum[3] += f64::from(u8::from(place == 1));
                sum[4] += f64::from(out);
            }
            sum.map(|x| x / games as f64)
        })
        .collect()
}

/// 打 games 局，玩家都按 weights 抽，记下 marks 这几个回合各人的阵容。返回每局的（各玩家的打法，结果）
#[allow(clippy::too_many_arguments)]
pub fn lobbies(
    deck: &Deck,
    catalog: &Catalog,
    market: &Market,
    policies: &[Policy],
    weights: &[f64],
    games: usize,
    players: usize,
    marks: &[i32],
    seed: u64,
) -> Vec<(Vec<usize>, Game)> {
    let sampler = Sampler::new(weights);
    (0..games)
        .into_par_iter()
        .map(|k| {
            let mut rng = Rng(seed ^ (k as u64).wrapping_mul(0xD6E8_FEB8_6659_FD93));
            let chosen: Vec<usize> = (0..players).map(|_| sampler.pick(&mut rng)).collect();
            let seats: Vec<&Policy> = chosen.iter().map(|&i| &policies[i]).collect();
            let game = play(deck, catalog, market, &seats, marks, &mut rng);
            (chosen, game)
        })
        .collect()
}
