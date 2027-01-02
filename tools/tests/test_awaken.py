from autochess_tools import awaken, data


def test_awakened_json_is_current() -> None:
    """data/awakened.json、卡面文字和按现在的方案、data/cards.json 现算的一样（改了原卡或方案要重跑 just awaken）。"""
    cards = awaken.awakened_cards()
    assert awaken.AWAKENED.read_text(encoding="utf-8") == awaken.cards_json(cards)
    assert awaken.TEXTS.read_text(encoding="utf-8") == awaken.texts_json(cards)


def test_every_character_has_a_template() -> None:
    assert [card["id"] for card in awaken.awakened_cards()] == [
        card_id + awaken.SUFFIX for card_id in data.ids("character")
    ]


def test_keep_range() -> None:
    """范围不加宽的两张（KEEP_RANGE），都还是对方前两位：大王花觉醒只加伤害（10 → 15），美杜莎女王多一个清除的时机。"""
    cards = {card["id"]: card for card in awaken.awakened_cards()}

    def special(card_id: str, effect: str) -> dict:
        skills = cards[card_id].get("special_skills")
        assert isinstance(skills, dict)
        value = skills[effect]
        assert isinstance(value, dict)
        return value

    assert special("rafflesia_awakened", "damage_targets") == {
        "timings": ["on_enter"],
        "target": "enemy_first",
        "count": 2,
        "amount": 15,
    }
    assert special("medusa_awakened", "clear_skills") == {
        "timings": ["on_enter", "on_engage"],
        "target": "enemy_first",
        "count": 2,
    }
