# InnerSight card network

The network expects one card at a time. It locates the center and size of the
card, then reads a 64 × 96 crop. A separate color classifier uses the box in
the original frame. Empty frames train the network to reject background.

## Train and check the reference model

Run from the repository root with the five original capture directories.
For a smaller collection, pass only the directories you recorded.

```bash
uv sync --locked
datasets=(
  --dataset datasets/own-cards
  --dataset datasets/phone-cards
  --dataset datasets/classic-cards
  --dataset datasets/classic-cards-2
  --dataset datasets/own-cards-blurry
)
uv run python -m training.train "${datasets[@]}" \
  --epochs 100 --batch-size 96 --size 320 --seed 42 --output runs/cards
uv run python scripts/measure_rank_reading.py "${datasets[@]}" \
  --weights runs/cards/card.onnx --min-confidence 0.5
```

The v0.1.7 Tilt run on December 13, 2026 used PyTorch 2.15.0 on an RTX 3090. It started with
random weights. Its 6,025 training frames came from guided recordings, with
boxes defined by the capture guide. The fifth dataset contributed 325 of these.
No pretrained model, teacher predictions or collected examples were used in
training. The trainer rotates cards by up to 38° around both upright and
upside down. It computes a box around all four rotated corners and limits
scale and translation to keep that box in the image. Newly exposed pixels
use the same gray as the detector's padding. Blur, color and lighting vary
in memory.
The trainer also replaces some empty frames with noise. CUDA runs can differ
even with the same seed.

## Validation

Each guided burst belongs entirely to one split. The validation split has 1,185
card frames and 20 empty frames. Each was evaluated twice, as recorded and
turned 180 degrees. A missing reading counts as a missed rank. Only rank is
scored here. The comparison uses the same 0.50 threshold for
both networks.

| Measurement | v0.1.6 | v0.1.7 (Tilt) |
| --- | ---: | ---: |
| Correct ranks on the four standard datasets | 2,239 / 2,240 | 2,240 / 2,240 |
| Correct ranks on the blurry dataset | 130 / 130 | 126 / 130 |
| Correct 6 and 9 readings across all five | 340 / 340 | 340 / 340 |
| False detections on empty views | 0 / 40 | 0 / 40 |
| Correct ranks after simulated 30° rotation | 223 / 348 | 346 / 348 |
| Correct ranks after simulated 45° rotation | 9 / 320 | 306 / 320 |
| ONNX file size in bytes | 2,757,715 | 2,757,715 |
| Median desktop CPU inference | 1.52 ms | 1.52 ms |

Tilt read four frames of one blurry upside-down green 0 as a 1. Both
color classifiers marked those frames unreadable. The previous network
misread one upside-down 3 as a 5. The tilt checks rotated the first frame
of each validation burst in both directions and excluded clipped guides.
For the full method and rank-plus-color results, see the
[rotation and Theta comparison](../mobile/docs/theta.md).

Timings cover ONNX Runtime on a Ryzen 7 5800X with four CPU threads. Each
export ran five passes over the same 290 phone frames. Camera capture,
input preparation, color and speech are excluded. Phone latency can differ.

These are development results. They were used to select the model. The same
cameras, rooms and decks appear in both splits, and a burst contains similar
frames. Check new rooms, backlighting, partial cards, empty hands and real
phones before relying on these numbers for a release.

## Model files

All three clients use the same static ONNX graph. Its input is one RGB image
scaled to 0–1, padded with gray (114) and shaped `[1, 3, 320, 320]`. Its
`[1, 22]` output gives center x, center y, width and height in square input
pixels, then 18 rank scores in the order of `innersight.cards.RANKS`. Each
score combines card presence and the probability of that rank. An empty
frame should have all scores below the threshold.

Install `card.onnx` and `model_config.json` together in `mobile/assets/models/`.
Keep the training checkpoint `card.pt` outside the app. The reference export
has SHA-256 `66b2430ee0b3531e7cf6dc0d3b3e0459c06688b6be7fc48e69f28a6953507a96`.
Include the [MIT License](../LICENSE) when distributing the weights.

To roll back, download `card.onnx` and `model_config.json` together from
[v0.1.6](https://github.com/morre95/InnerSight/releases/tag/v0.1.6), verify
them against that release's `SHA256SUMS`, replace the pair and rebuild the
apps. Its matching `card.pt` is available for further training.
