"""Train InnerSight's card network from random weights on guided recordings."""

import argparse
import json
import math
from pathlib import Path
from time import perf_counter

import cv2
import onnx
import torch
from torch import Tensor
from torch.nn import functional as F

from innersight.announcement import SPOKEN_RANKS
from innersight.cards import BACK_RANK, RANKS, WILD_RANKS
from training.frames import Frames, load_frames
from training.network import CardNetwork


def augment(frames: Frames) -> Frames:
    """Rotate around the card, vary its size and lighting. Never mirror a digit."""
    images, ranks, boxes = frames
    count = len(images)
    device = images.device
    params = torch.rand(count, 7, device=device) * 2 - 1
    angle = params[:, 0] * math.radians(38)
    scale = 1.15 + params[:, 1:2] * 0.43
    direction = torch.where(params[:, 2] < 0, -1, 1)
    c, s = angle.cos() * direction, angle.sin() * direction
    rotation = torch.stack([c, -s, s, c], dim=1).view(-1, 2, 2)
    # The guide labels were axis aligned. Cover all four rotated corners.
    envelope = (rotation.abs() @ boxes[:, 2:, None]).squeeze(-1)
    scale = torch.minimum(scale, 0.96 / envelope.amax(dim=1, keepdim=True).clamp(min=0.01))
    transform = rotation / scale[:, :, None]
    centers = torch.where((ranks < 0)[:, None], 0.5, boxes[:, :2])
    sizes = envelope * scale
    target = centers + params[:, 3:5] * 0.12
    margin = sizes * 0.5
    target = target.clamp(margin, 1 - margin)
    target = torch.where((ranks < 0)[:, None], centers, target)
    shift = (2 * centers - 1)[:, :, None] - transform @ (2 * target - 1)[:, :, None]
    matrix = torch.cat((transform, shift), dim=2)
    grid = F.affine_grid(matrix, images.shape, align_corners=False)
    # Match the gray letterbox where rotation exposes the outer frame.
    images = F.grid_sample(images.float() / 255 - 114 / 255, grid, align_corners=False)
    images = images + 114 / 255
    # Out-of-focus cards and dim rooms are common on the front camera.
    blurred = F.avg_pool2d(images, 7, stride=1, padding=3)
    mix = (torch.rand(count, 1, 1, 1, device=device) * 3 - 1.9).clamp(0, 1)
    images = torch.lerp(images, blurred, mix)
    gain = (1 + params[:, 5] * 0.42)[:, None, None, None]
    tint = torch.rand(count, 3, 1, 1, device=device) * 0.3 - 0.15
    images = (images * (gain + tint) + params[:, 6, None, None, None] * 0.1).clamp(0, 1)
    # Teach both heads to reject static as well as an empty room.
    static = (ranks < 0) & (params[:, 2] > 0.6)
    images = torch.where(static[:, None, None, None], torch.rand_like(images), images)
    return Frames(images, ranks, torch.cat([target, sizes], dim=1))


def loss(model: CardNetwork, frames: Frames) -> Tensor:
    images, ranks, boxes = frames
    heat, proposals = model.locate(images)
    # Cells around each card's center learn its box. All other cells learn background.
    distance = (model.cells - boxes[:, None, :2]).abs()
    radius = (boxes[:, None, 2:] * 0.2).clamp(min=9 / model.size)
    positive = (distance < radius).all(dim=2) & (ranks >= 0)[:, None]
    heat_loss = F.binary_cross_entropy_with_logits(heat, positive.float(), reduction="none")
    heat_loss = (heat_loss * (1 + 9 * positive)).mean()
    error = F.smooth_l1_loss(
        proposals, boxes[:, None].expand_as(proposals), beta=0.025, reduction="none"
    )
    box_loss = (error.sum(2) * positive).sum() / positive.sum().clamp(min=1)

    # Train the reader on jittered guide boxes so it tolerates locator errors.
    jitter = torch.rand_like(boxes) * 2 - 1
    crop_boxes = boxes + boxes[:, 2:].repeat(1, 2) * jitter * 0.12
    background = ranks < 0
    random_crops = torch.rand_like(boxes) * 0.5 + 0.2
    crop_boxes = torch.where(background[:, None], random_crops, crop_boxes)
    logits = model.read(images, crop_boxes)
    rank_loss = F.cross_entropy(logits, torch.where(background, len(RANKS), ranks))
    return rank_loss + heat_loss * 3 + box_loss * 8


def train(frames: Frames, epochs: int, batch_size: int) -> CardNetwork:
    device = frames.images.device
    model = CardNetwork(frames.images.shape[-1]).to(device, memory_format=torch.channels_last)
    optimizer = torch.optim.AdamW(model.parameters(), lr=0.002)
    schedule = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, epochs, eta_min=0.00005)
    use_bf16 = device.type == "cuda" and torch.cuda.is_bf16_supported()
    for epoch in range(epochs):
        start = perf_counter()
        total = torch.zeros((), device=device)
        order = torch.randperm(len(frames.ranks), device=device)
        for indices in order.split(batch_size):
            batch = augment(Frames(*(tensor[indices] for tensor in frames)))
            optimizer.zero_grad(set_to_none=True)
            with torch.autocast(device.type, dtype=torch.bfloat16, enabled=use_bf16):
                value = loss(model, batch)
            value.backward()
            optimizer.step()
            total += value.detach() * len(indices)
        schedule.step()
        print(
            f"epoch {epoch + 1} loss {total.item() / len(order):.4f} {perf_counter() - start:.1f}s",
            flush=True,
        )
    return model.eval().cpu()


def export(model: CardNetwork, directory: Path) -> None:
    """Write a self-contained model and the rank order the app needs to interpret it."""
    directory.mkdir(parents=True, exist_ok=True)
    inputs = (torch.zeros(1, 3, model.size, model.size),)
    program = torch.onnx.export(
        model.eval(),
        inputs,
        input_names=["image"],
        output_names=["card"],
        opset_version=18,
        dynamo=True,
    )
    graph = program.model_proto
    # Exporter debugging metadata can include local paths and stack traces.
    for node in graph.graph.node:
        node.ClearField("metadata_props")
    onnx.checker.check_model(graph)
    onnx.save(graph, directory / "card.onnx")
    config = {
        "input_size": model.size,
        "output_shape": [1, 4 + len(RANKS)],
        "ranks": RANKS,
        "wild_ranks": WILD_RANKS,
        "back_rank": BACK_RANK,
        "spoken_ranks": SPOKEN_RANKS,
    }
    (directory / "model_config.json").write_text(json.dumps(config, indent=2) + "\n")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", type=Path, action="append", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument(
        "--include-collected", action="store_true", help="Also use reviewed game and inbox labels"
    )
    parser.add_argument("--epochs", type=int, default=80)
    parser.add_argument("--batch-size", type=int, default=96)
    parser.add_argument("--size", type=int, default=320)
    parser.add_argument("--seed", type=int, default=42)
    args = parser.parse_args()
    if args.size < 64 or args.size % 16:
        parser.error("--size must be a multiple of 16 at least 64")
    if min(args.epochs, args.batch_size) < 1:
        parser.error("--epochs and --batch-size must be positive")
    torch.manual_seed(args.seed)
    cv2.setNumThreads(1)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print(f"Preparing guided recordings for {device}", flush=True)
    frames = load_frames(args.dataset, "train", args.size, include_collected=args.include_collected)
    print(f"Training on {len(frames.ranks)} frames", flush=True)
    frames = Frames(*(v.to(device) for v in frames))
    model = train(frames, args.epochs, args.batch_size)
    args.output.mkdir(parents=True, exist_ok=True)
    torch.save(model.state_dict(), args.output / "card.pt")
    export(model, args.output)


if __name__ == "__main__":
    main()
