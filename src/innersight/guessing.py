"""The guessing game: guess the card you hold while blindfolded, then score your own guess."""

import time
from collections import Counter
from collections.abc import Callable, Sequence
from dataclasses import dataclass
from enum import StrEnum

from innersight.announcement import (
    CardWatcher,
    spoken_name,
    with_warning,
)
from innersight.cards import CARD_BACK, Card, CardFace

READY_PHRASE = "The machine is ready"
# Said when the front of a card has settled in view. The name of the card is not said until
# the player asks for it, so they can guess with the card already in place.
CARD_READY_PHRASE = "Card ready"
# Said for the back of a card, in place of its name: the player cannot see which side they
# hold up.
BACK_SIDE_PHRASE = "Back side. Turn the card"
NEXT_CARD_PHRASE = "Locked in. Next card"
LAST_CARD_PHRASE = "Locked in. Last card"
NO_CARD_PHRASE = "Hold up a card first"
NO_ANSWER_PHRASE = "Answer first"
# Said when an answer is given to a card that has not been read aloud yet.
REVEAL_FIRST_PHRASE = "Reveal the card first"
SESSION_FINISHED_PHRASE = "Session finished"
# Said before the name of the card when the reading of a round is corrected.
CORRECTION_PHRASE = "Correction"

# How long after a card is first read a surer reading may still replace it. After that, another
# card in view is taken for the next card held up too early, and is ignored.
CORRECTION_SECONDS = 5.0


class GuessOutcome(StrEnum):
    """How a guess turned out. The value is what the voice says for it."""

    BOTH_RIGHT = "both right"
    COLOR_RIGHT = "color right"
    RANK_RIGHT = "rank right"
    MISS = "miss"


@dataclass(frozen=True)
class GuessRound:
    """One card of a session: what the model read, how sure it was, and how the guess went."""

    face: CardFace
    confidence: float
    outcome: GuessOutcome


class GuessingSession:
    """Runs the rounds of one game and speaks every step, so it can be played blindfolded.

    A round starts when the front of a card settles in view. The voice only says that the card
    is ready, and the player guesses. They then have the card read aloud, answer as often as
    they like, and lock in; the last answer counts.

    `clock` gives the time in seconds; only the difference between two readings is used.
    With `speaks_result` the count of every answer is said when the session ends; without it
    the voice only says that the session is finished.
    """

    def __init__(
        self,
        card_count: int,
        say: Callable[[str], None],
        clock: Callable[[], float] = time.monotonic,
        speaks_result: bool = False,
    ) -> None:
        self.card_count = card_count
        self._say = say
        self._clock = clock
        self._speaks_result = speaks_result
        self._watcher = CardWatcher()
        self._card: Card | None = None
        self._round_started_at = 0.0
        self._is_revealed = False
        self._answer: GuessOutcome | None = None
        self._rounds: list[GuessRound] = []
        say(READY_PHRASE)

    @property
    def rounds(self) -> Sequence[GuessRound]:
        """The rounds that are locked in, in the order they were played."""
        return tuple(self._rounds)

    @property
    def card(self) -> Card | None:
        """The card of the round being played, or None while waiting for the next card."""
        return self._card

    @property
    def is_revealed(self) -> bool:
        """Whether the card of the round being played has been read aloud."""
        return self._is_revealed

    @property
    def answer(self) -> GuessOutcome | None:
        """The latest answer in the round being played."""
        return self._answer

    @property
    def is_finished(self) -> bool:
        return len(self._rounds) == self.card_count

    def observe(self, cards: Sequence[Card]) -> Card | None:
        """Take in the cards recognized in one frame; return the card of the round if it changed.

        A card that settles in view while no round is being played starts the next round.
        The player is told that it is ready, not which card it is. The back of a card starts
        no round, as there is nothing to guess; the player is told to turn the card.
        While a round is being played, a surer reading may correct its card for a short time.
        On every frame that neither starts a round nor corrects its card, None is returned.

        A card held too close to the camera is still read, and the player is told to move it.
        So are they when a card cut off at an edge of the view cannot be told.
        """
        sighting = self._watcher.observe(cards)
        if self.is_finished:
            return None
        round_card, phrase = self._take_in(sighting.settled_card)
        warning = sighting.holding_warning
        if warning is not None:
            # With nothing new to say, what was last said of the card being played is said
            # again.
            phrase = with_warning(phrase or self._phrase_for_round(), warning)
        if phrase is not None:
            self._say(phrase)
        return round_card

    def _phrase_for_round(self) -> str | None:
        """What tells the player where the round being played stands; None between rounds."""
        if self._card is None:
            return None
        return spoken_name(self._card.face) if self._is_revealed else CARD_READY_PHRASE

    def _take_in(self, settled_card: Card | None) -> tuple[Card | None, str | None]:
        """Let a card that settled start or correct a round.

        Returns the card of the round if it changed, and what to say about the settled card.
        """
        if settled_card is None:
            return None, None
        if self._card is not None:
            return self._correct_card(self._card, settled_card)
        if settled_card.face == CARD_BACK:
            return None, BACK_SIDE_PHRASE
        self._card = settled_card
        self._round_started_at = self._clock()
        return settled_card, CARD_READY_PHRASE

    def _correct_card(self, card: Card, settled_card: Card) -> tuple[Card | None, str | None]:
        """Replace the card of the round with another reading that the model is surer of.

        A card misread at a distance is often read right once it is held closer. Before the
        card is read aloud nothing is said, as the player has not heard the first reading.
        After that the new card is said, and the answer given so far is dropped, as it was an
        answer to the card that was read first.
        Returns the new card of the round and what to say, or neither if the reading is not
        taken.
        """
        is_other_card = settled_card.face not in (card.face, CARD_BACK)
        is_surer = settled_card.detection.confidence > card.detection.confidence
        is_in_time = self._clock() - self._round_started_at <= CORRECTION_SECONDS
        if not (is_other_card and is_surer and is_in_time):
            return None, None
        self._card = settled_card
        if not self._is_revealed:
            return settled_card, None
        self._answer = None
        return settled_card, f"{CORRECTION_PHRASE}. {spoken_name(settled_card.face)}"

    def give_answer(self, outcome: GuessOutcome) -> None:
        """Say the outcome, and make it the answer of the round being played.

        Only a card that was read aloud can be answered. Without one the outcome is not
        said; the player is told to hold up a card, or to reveal the one that is ready.
        """
        if self._card is None:
            self._say(NO_CARD_PHRASE)
            return
        if not self._is_revealed:
            self._say(REVEAL_FIRST_PHRASE)
            return
        self._say(outcome)
        self._answer = outcome

    def advance(self) -> GuessRound | None:
        """Take the round one step on; return the round if that ended it, and None otherwise.

        The first step reads the card aloud. The next one locks in the latest answer, which
        ends the round. One control does both, so a blindfolded player has one to find.
        """
        if self._card is None:
            self._say(NO_CARD_PHRASE)
            return None
        if not self._is_revealed:
            self._is_revealed = True
            self._say(spoken_name(self._card.face))
            return None
        return self._lock_in(self._card)

    def _lock_in(self, card: Card) -> GuessRound | None:
        """End the round with its latest answer; return the round, or None without an answer."""
        if self._answer is None:
            self._say(NO_ANSWER_PHRASE)
            return None
        locked_round = GuessRound(card.face, card.detection.confidence, self._answer)
        self._rounds.append(locked_round)
        self._card = None
        self._is_revealed = False
        self._answer = None
        self._say(self._phrase_after_locking_in())
        return locked_round

    def _phrase_after_locking_in(self) -> str:
        cards_left = self.card_count - len(self._rounds)
        if cards_left == 0:
            return spoken_summary(self._rounds) if self._speaks_result else SESSION_FINISHED_PHRASE
        return LAST_CARD_PHRASE if cards_left == 1 else NEXT_CARD_PHRASE


def count_outcomes(rounds: Sequence[GuessRound]) -> dict[GuessOutcome, int]:
    """How many rounds ended with each outcome, with every outcome present."""
    counts = Counter(played_round.outcome for played_round in rounds)
    return {outcome: counts[outcome] for outcome in GuessOutcome}


def spoken_summary(rounds: Sequence[GuessRound]) -> str:
    """What the voice says when a session ends and the result is to be spoken."""
    counts = ", ".join(f"{outcome} {count}" for outcome, count in count_outcomes(rounds).items())
    return f"{SESSION_FINISHED_PHRASE}. {counts}."
