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

The December 13, 2026 run used PyTorch 2.15.0 on an RTX 3090. It started with
random weights. Its 6,025 training frames came from guided recordings, with
boxes defined by the capture guide. The fifth dataset contributed 325 of these.
No pretrained model, teacher predictions or collected examples were used in
training. Rotation, blur, scale, color and lighting changes happen in memory.
The trainer also replaces some empty frames with noise. CUDA runs can differ
even with the same seed.

## Validation

Each guided burst belongs entirely to one split. The validation split has 1,185
card frames and 20 empty frames. Each was evaluated twice, as recorded and
turned 180 degrees. A missing reading counts as a missed rank. Only rank is
scored here. The comparison uses the previous mobile ONNX file and the same
0.50 threshold for both networks.

| Measurement | Previous mobile model | InnerSight |
| --- | ---: | ---: |
| Correct ranks on the four standard datasets | 2,230 / 2,240 | 2,239 / 2,240 |
| Correct ranks on the blurry dataset | 120 / 130 | 130 / 130 |
| Correct 6 and 9 readings across all five | 340 / 340 | 340 / 340 |
| False detections on empty views | 0 / 40 | 0 / 40 |
| Correct ranks with box overlap of at least 0.50 IoU | 2,330 / 2,370 | 2,352 / 2,370 |
| File size in bytes | 9,869,019 | 2,757,715 |
| Median CPU inference on standard views | 17.71 ms | 1.62 ms |

The one rank error was an upside-down 3 read as a 5. Box overlap compares the
model rectangle to the capture guide. A card held outside the guide can score
poorly even if the detected box is accurate. Timings use ONNX Runtime on a
Ryzen 7 5800X with four CPU threads, excluding frame preparation and decoding.
They do not measure performance on a phone.

These are development results. They were used to select the model. The same
cameras, rooms and decks appear in both splits, and a burst contains similar
frames. Check new rooms, backlighting, partial cards, empty hands and real
phones before relying on these numbers for a release.

## Model files

Both clients use the same static ONNX graph. Its input is one RGB image
scaled to 0–1, padded with gray (114) and shaped `[1, 3, 320, 320]`. Its
`[1, 22]` output gives center x, center y, width and height in square input
pixels, then 18 rank scores in the order of `innersight.cards.RANKS`. Each
score combines card presence and the probability of that rank. An empty
frame should have all scores below the threshold.

Install `card.onnx` and `model_config.json` together in `mobile/assets/models/`.
Keep the training checkpoint `card.pt` outside the app. The reference export
has SHA-256 `38847c84c801f6ef558cdc18371b13e18ba4cc1fd1e8365dc5d57598f4800b60`.
Include the [MIT License](../LICENSE) when distributing the weights.
