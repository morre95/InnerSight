from dataclasses import replace

import pytest

from innersight.announcement import SPOKEN_RANKS, STABLE_FRAME_COUNT, CardAnnouncer, spoken_name
from innersight.cards import (
    CARD_BACK,
    RANKS,
    Box,
    Card,
    CardColor,
    CardFace,
    CardMove,
    Detection,
)

NO_CARDS: list[Card] = []


def make_card(color: CardColor, rank: str, confidence: float = 0.9) -> Card:
    return Card(Detection(rank=rank, confidence=confidence, box=Box(0, 0, 10, 10)), color)


RED_SEVEN = make_card(CardColor.RED, "7")
BLUE_SKIP = make_card(CardColor.BLUE, "skip")
UNREADABLE_SEVEN = make_card(CardColor.UNKNOWN, "7")
RED_SEVEN_TOO_CLOSE = replace(RED_SEVEN, is_too_close=True)
RED_SEVEN_CUT_OFF = replace(RED_SEVEN, needed_move=CardMove.LEFT)
BLUE_SKIP_CUT_OFF = replace(BLUE_SKIP, needed_move=CardMove.LEFT)
UNREADABLE_CUT_OFF = replace(UNREADABLE_SEVEN, needed_move=CardMove.LEFT)


def make_announcer() -> tuple[CardAnnouncer, list[str]]:
    spoken: list[str] = []
    return CardAnnouncer(spoken.append), spoken


def show(announcer: CardAnnouncer, cards: list[Card], frame_count: int) -> None:
    for _ in range(frame_count):
        announcer.observe(cards)


@pytest.mark.parametrize(
    ("face", "expected_words"),
    [
        (CardFace(CardColor.RED, "7"), "red seven"),
        (CardFace(CardColor.BLUE, "+2"), "blue draw two"),
        (CardFace(CardColor.WILD, "wild"), "wild"),
        (CardFace(CardColor.WILD, "+4"), "wild draw four"),
        (CardFace(CardColor.WILD, "shuffle"), "wild shuffle"),
        (CardFace(CardColor.WILD, "customizable"), "wild customizable"),
        (CARD_BACK, "card back"),
    ],
)
def test_speaks_the_color_and_then_the_rank_in_words(face: CardFace, expected_words: str) -> None:
    assert spoken_name(face) == expected_words


def test_speaks_an_unknown_rank_as_it_is_written() -> None:
    assert spoken_name(CardFace(CardColor.GREEN, "color_change")) == "green color_change"


def test_every_rank_has_spoken_words() -> None:
    assert set(RANKS) == set(SPOKEN_RANKS)


def test_announces_a_card_once_it_has_settled_in_view() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    assert spoken == ["red seven"]


def test_stays_quiet_until_the_card_has_settled() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT - 1)

    assert spoken == []


def test_does_not_repeat_a_card_that_stays_in_view() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT * 10)

    assert spoken == ["red seven"]


def test_announces_the_same_card_again_after_it_was_taken_away() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)
    show(announcer, NO_CARDS, STABLE_FRAME_COUNT)
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    assert spoken == ["red seven", "red seven"]


def test_does_not_repeat_a_card_after_a_brief_dropout() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)
    show(announcer, NO_CARDS, STABLE_FRAME_COUNT - 1)
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    assert spoken == ["red seven"]


def test_announces_a_new_card_that_replaces_the_old_one() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)
    show(announcer, [BLUE_SKIP], STABLE_FRAME_COUNT)

    assert spoken == ["red seven", "blue skip"]


def test_stays_quiet_while_the_reading_keeps_changing() -> None:
    announcer, spoken = make_announcer()

    for _ in range(STABLE_FRAME_COUNT):
        announcer.observe([RED_SEVEN])
        announcer.observe([BLUE_SKIP])

    assert spoken == []


def test_announces_the_most_confident_card_when_several_are_in_view() -> None:
    announcer, spoken = make_announcer()
    faint_card = make_card(CardColor.GREEN, "2", confidence=0.5)
    clear_card = make_card(CardColor.YELLOW, "reverse", confidence=0.95)

    show(announcer, [faint_card, clear_card], STABLE_FRAME_COUNT)

    assert spoken == ["yellow reverse"]


def test_does_not_announce_a_card_whose_color_could_not_be_read() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [UNREADABLE_SEVEN], STABLE_FRAME_COUNT * 3)

    assert spoken == []


def test_announces_a_card_once_its_color_is_read_after_frames_where_it_was_not() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [UNREADABLE_SEVEN], STABLE_FRAME_COUNT)

    for _ in range(STABLE_FRAME_COUNT):
        show(announcer, [RED_SEVEN], 1)
        show(announcer, [UNREADABLE_SEVEN], 1)

    assert spoken == ["red seven"]


def test_does_not_take_a_card_for_gone_while_its_color_cannot_be_read() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    show(announcer, [UNREADABLE_SEVEN], STABLE_FRAME_COUNT)
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    assert spoken == ["red seven"]


def test_says_the_card_and_that_it_is_too_close_when_it_settles_too_close() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN_TOO_CLOSE], STABLE_FRAME_COUNT)

    assert spoken == ["red seven. Too close"]


def test_says_the_card_again_with_the_warning_when_it_is_moved_too_close() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    show(announcer, [RED_SEVEN_TOO_CLOSE], STABLE_FRAME_COUNT)

    assert spoken == ["red seven", "red seven. Too close"]


def test_warns_only_once_while_the_card_stays_too_close() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN_TOO_CLOSE], STABLE_FRAME_COUNT * 5)

    assert spoken == ["red seven. Too close"]


def test_warns_again_when_the_card_comes_too_close_a_second_time() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [RED_SEVEN_TOO_CLOSE], STABLE_FRAME_COUNT)
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    show(announcer, [RED_SEVEN_TOO_CLOSE], STABLE_FRAME_COUNT)

    assert spoken == ["red seven. Too close", "red seven. Too close"]


def test_does_not_warn_about_a_card_that_is_too_close_for_a_moment() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    show(announcer, [RED_SEVEN_TOO_CLOSE], STABLE_FRAME_COUNT - 1)
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    assert spoken == ["red seven"]


def test_warns_without_a_name_when_the_card_too_close_could_not_be_read() -> None:
    announcer, spoken = make_announcer()
    unreadable_and_too_close = replace(UNREADABLE_SEVEN, is_too_close=True)

    show(announcer, [unreadable_and_too_close], STABLE_FRAME_COUNT)

    assert spoken == ["Too close"]


def test_says_only_the_card_when_it_can_be_told_though_it_is_cut_off_at_an_edge() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [RED_SEVEN_CUT_OFF], STABLE_FRAME_COUNT * 5)

    assert spoken == ["red seven"]


def test_says_nothing_when_a_card_that_was_told_drifts_to_an_edge() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    show(announcer, [RED_SEVEN_CUT_OFF], STABLE_FRAME_COUNT * 5)

    assert spoken == ["red seven"]


def test_says_the_move_when_the_card_cut_off_cannot_be_read() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [UNREADABLE_CUT_OFF], STABLE_FRAME_COUNT)

    assert spoken == ["Move left"]


def test_says_the_move_when_the_card_cut_off_is_read_as_another_card_in_every_frame() -> None:
    announcer, spoken = make_announcer()

    for frame_number in range(STABLE_FRAME_COUNT):
        announcer.observe([RED_SEVEN_CUT_OFF if frame_number % 2 == 0 else BLUE_SKIP_CUT_OFF])

    assert spoken == ["Move left"]


def test_says_the_move_once_while_the_card_stays_cut_off_then_the_card_in_view() -> None:
    announcer, spoken = make_announcer()

    show(announcer, [UNREADABLE_CUT_OFF], STABLE_FRAME_COUNT * 5)
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    assert spoken == ["Move left", "red seven"]


def test_says_the_new_move_when_the_card_is_cut_off_at_another_edge() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [UNREADABLE_CUT_OFF], STABLE_FRAME_COUNT)

    show(announcer, [replace(UNREADABLE_CUT_OFF, needed_move=CardMove.DOWN)], STABLE_FRAME_COUNT)

    assert spoken == ["Move left", "Move down"]


def test_says_the_card_again_with_the_move_when_it_can_no_longer_be_read_at_an_edge() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    show(announcer, [UNREADABLE_CUT_OFF], STABLE_FRAME_COUNT)

    assert spoken == ["red seven", "red seven. Move left"]


def test_does_not_say_the_move_of_a_card_unreadable_at_an_edge_for_a_moment() -> None:
    announcer, spoken = make_announcer()
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    show(announcer, [UNREADABLE_CUT_OFF], STABLE_FRAME_COUNT - 1)
    show(announcer, [RED_SEVEN], STABLE_FRAME_COUNT)

    assert spoken == ["red seven"]
