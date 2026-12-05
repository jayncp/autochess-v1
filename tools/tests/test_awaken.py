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
