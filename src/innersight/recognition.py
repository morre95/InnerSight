"""Recognize the cards in a frame: detect each card, then read its color."""

from typing import Protocol

import numpy as np

from innersight.cards import Box, Card, CardColor, CardMove, Detection, fixed_color
from innersight.color import classify_card_color

# A card whose box is as tall or as wide as this share of the frame does not fit in the view.
FULL_VIEW_FRACTION = 0.98

# A box that comes this near an edge of the frame, as a share of the frame, is taken for a
# card that goes on outside the view.
EDGE_FRACTION = 0.01


class CardDetector(Protocol):
    def detect(self, frame_bgr: np.ndarray) -> list[Detection]: ...


def recognize_cards(frame_bgr: np.ndarray, detector: CardDetector) -> list[Card]:
    return [_recognize(frame_bgr, detection) for detection in detector.detect(frame_bgr)]


def _recognize(frame_bgr: np.ndarray, detection: Detection) -> Card:
    is_too_close = _fills_the_view(detection.box, frame_bgr)
    return Card(
        detection=detection,
        color=_read_color(frame_bgr, detection),
        is_too_close=is_too_close,
        # A card too close is cut off as well, but no move to a side helps it.
        needed_move=None if is_too_close else _move_into_view(detection.box, frame_bgr),
    )


def _fills_the_view(box: Box, frame_bgr: np.ndarray) -> bool:
    frame_height, frame_width = frame_bgr.shape[:2]
    return (
        box.y2 - box.y1 >= FULL_VIEW_FRACTION * frame_height
        or box.x2 - box.x1 >= FULL_VIEW_FRACTION * frame_width
    )


def _move_into_view(box: Box, frame_bgr: np.ndarray) -> CardMove | None:
    """The move that brings a card cut off at an edge of the frame back into view.

    It is None for a card that is wholly in view. The webcam faces the player and the frame
    is not mirrored, so the left of the frame is the player's right. A card cut off at a
    corner gets the move to the side first; the other follows once that edge is clear.
    """
    frame_height, frame_width = frame_bgr.shape[:2]
    margin_x = EDGE_FRACTION * frame_width
    margin_y = EDGE_FRACTION * frame_height
    is_cut_off_left = box.x1 <= margin_x
    is_cut_off_right = box.x2 >= frame_width - margin_x
    if is_cut_off_left != is_cut_off_right:
        return CardMove.LEFT if is_cut_off_left else CardMove.RIGHT
    is_cut_off_at_top = box.y1 <= margin_y
    is_cut_off_at_bottom = box.y2 >= frame_height - margin_y
    if is_cut_off_at_top != is_cut_off_at_bottom:
        return CardMove.DOWN if is_cut_off_at_top else CardMove.UP
    return None


def _read_color(frame_bgr: np.ndarray, detection: Detection) -> CardColor:
    """Only a number or action card has a color to read from the picture."""
    return fixed_color(detection.rank) or classify_card_color(crop_box(frame_bgr, detection.box))


def crop_box(frame_bgr: np.ndarray, box: Box) -> np.ndarray:
    """The part of the frame inside the box, as a view of the frame."""
    return frame_bgr[box.y1 : box.y2, box.x1 : box.x2]
