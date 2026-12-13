"""A single-card detector. Locate the card in a scene, then read a fixed-size crop."""

import torch
from torch import Tensor, nn
from torch.nn import functional as F

from innersight.cards import RANKS


def _block(inputs: int, outputs: int, stride: int = 1) -> nn.Sequential:
    return nn.Sequential(
        nn.Conv2d(inputs, outputs, 3, stride, 1, bias=False),
        nn.BatchNorm2d(outputs),
        nn.SiLU(),
    )


def _centers(height: int, width: int) -> Tensor:
    y, x = torch.meshgrid(
        (torch.arange(height) + 0.5) / height,
        (torch.arange(width) + 0.5) / width,
        indexing="ij",
    )
    return torch.stack((x, y), dim=2)


class CardNetwork(nn.Module):
    def __init__(self, size: int):
        super().__init__()
        self.size = size
        self.register_buffer("cells", _centers(size // 16, size // 16).view(1, -1, 2))
        self.register_buffer("crop_grid", _centers(96, 64) * 2 - 1)
        self.locator = nn.Sequential(
            _block(3, 16, 2),
            _block(16, 24, 2),
            _block(24, 32),
            _block(32, 48, 2),
            _block(48, 48),
            _block(48, 64, 2),
            _block(64, 80),
            _block(80, 80),
            _block(80, 64),
            nn.Conv2d(64, 5, 1),
        )
        self.reader = nn.Sequential(
            _block(3, 24, 2),
            _block(24, 32),
            _block(32, 48, 2),
            _block(48, 48),
            _block(48, 64, 2),
            _block(64, 80),
            _block(80, 96, 2),
            _block(96, 128),
            _block(128, 128),
            nn.AdaptiveAvgPool2d(1),
            nn.Flatten(),
            nn.Linear(128, len(RANKS) + 1),  # Last class rejects non-card crops.
        )

    def locate(self, images: Tensor) -> tuple[Tensor, Tensor]:
        features = self.locator(images).float().flatten(2).transpose(1, 2)
        centers = self.cells + features[:, :, 1:3] * 0.1
        sizes = features[:, :, 3:5].sigmoid()
        return features[:, :, 0], torch.cat((centers, sizes), dim=2)

    def read(self, images: Tensor, boxes: Tensor) -> Tensor:
        centers = boxes[:, None, None, :2] * 2 - 1
        grid = centers + self.crop_grid * boxes[:, None, None, 2:]
        crops = F.grid_sample(images, grid, align_corners=False)
        return self.reader(crops).float()

    def forward(self, images: Tensor) -> Tensor:
        """One box in square input pixels, then the joint probability of each rank."""
        heat, proposals = self.locate(images)
        weights = heat.softmax(dim=1).unsqueeze(2)
        boxes = (proposals * weights).sum(dim=1).clamp(0, 1)
        presence = heat.amax(dim=1, keepdim=True).sigmoid()
        ranks = self.read(images, boxes).softmax(dim=1)[:, :-1]
        return torch.cat((boxes * self.size, presence * ranks), dim=1)
