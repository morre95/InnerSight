"""Load guided capture bursts. A collected example may contain an old detector's box."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import NamedTuple

import numpy as np
import torch

from innersight.capture import ALL_BURSTS
from innersight.cards import RANKS
from innersight.dataset import CardDataset
from innersight.detector import letterbox


class Frames(NamedTuple):
    images: torch.Tensor  # RGB bytes, padded to a square
    ranks: torch.Tensor  # -1 for no card
    boxes: torch.Tensor  # center x, center y, width, height as fractions of the square


def load_frames(
    directories: list[Path], split: str, size: int, *, include_collected: bool = False
) -> Frames:
    expected = {
        name: burst.step.rank
        for burst in ALL_BURSTS
        if burst.split == split
        for name in burst.example_names
    }
    sources = []
    for directory in directories:
        dataset = CardDataset(directory)
        names = [
            name
            for name in dataset.example_names(split)
            if name in expected
            or (
                include_collected
                and ("_game_" in name or "_inbox_" in name)
                and not name.endswith("_turned")
            )
        ]
        if not names:
            raise ValueError(f"No eligible recordings in {directory}/{split}")
        sources.extend((dataset, name) for name in names)

    def prepare(source: tuple[CardDataset, str]):
        dataset, name = source
        image, cards = dataset.read_example(split, name)
        if name not in expected and len(cards) != 1:
            raise ValueError(f"Expected one collected card for {name}")
        rank = expected[name] if name in expected else cards[0].rank
        if [card.rank for card in cards] != ([] if rank is None else [rank]):
            raise ValueError(f"Unexpected label for {name}")
        h, w = image.shape[:2]
        rgb, scale, left, top = letterbox(image, size)
        if rank is None:
            return rgb, -1, [0.0] * 4
        box = cards[0].box
        if not (0 <= box.x1 < box.x2 <= w and 0 <= box.y1 < box.y2 <= h):
            raise ValueError(f"Invalid box for {name}")
        return (
            rgb,
            RANKS.index(rank),
            [
                ((box.x1 + box.x2) * scale / 2 + left) / size,
                ((box.y1 + box.y2) * scale / 2 + top) / size,
                (box.x2 - box.x1) * scale / size,
                (box.y2 - box.y1) * scale / size,
            ],
        )

    with ThreadPoolExecutor(max_workers=6) as pool:
        images, ranks, boxes = zip(*pool.map(prepare, sources), strict=True)
    return Frames(
        torch.from_numpy(np.stack(images)).permute(0, 3, 1, 2),
        torch.tensor(ranks),
        torch.tensor(boxes),
    )
