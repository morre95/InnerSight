# InnerSight

Recognizes the UNO card you hold up to a webcam and says it aloud. A fine-tuned YOLO detector
finds the card and reads its rank, HSV color analysis reads its color, and Pocket TTS speaks the
result.

## Setup

```bash
uv sync
```

On Linux, speech also needs the PortAudio system library (`portaudio` on Arch, `libportaudio2`
on Debian and Ubuntu).

The [v0.1.5 release](https://github.com/morre95/InnerSight/releases/tag/v0.1.5) includes
the trained detectors. For desktop, place `own-cards.pt` in `weights/`. For Android
or web, place `own-cards.onnx` in `mobile/assets/models/`. The mobile checkpoint
used to produce that export is `phone-cards.pt`. Verify downloads with the release's
`SHA256SUMS`.

## Record your own cards

The source checkout excludes trained weights. To train the detector on your own deck,
record the cards with your webcam.

```bash
uv run innersight capture
```

To add a second dataset:

```bash
uv run innersight capture --index 1 --dataset datasets/phone-cards
```

The tool walks through all 56 card designs, the back of a card and one step without a card. The
last two designs, wild shuffle and wild customizable, are only in some decks. For each step it
says the card aloud, for example "red seven", and shows a card-shaped outline at six different
places in the picture:

1. Hold the card so it fills the outline, with your fingers covering as little of it as possible.
2. Press `SPACE`. It records a short burst of frames and moves the outline.

Press `B` to go back through positions recorded in this session. Press `SPACE` to replace the
selected recording or `S` to resume without replacing it. The final screen also lets you press
`B` to go back or `SPACE` to finish.

During regular capture, press `S` to skip the rest of a card or `Q` to stop. Running the command
again continues with the positions that are not recorded yet.

The result is about 1,700 labeled images in `datasets/own-cards`, in the YOLO format. One position
of every card is held back for validation. The images show you and your room and stay on this
machine.

## Review the recordings

```bash
uv run innersight review
```

The tool shows each recorded position as its five frames side by side, with a green box where
the label says the card is. Look for a card that does not fill the box, the wrong card, blur, or
fingers over the symbols.

- `SPACE` keeps the position and moves on.
- `R` marks it for re-capture.
- `B` goes back one position.
- `Q`, or closing the window, finishes the review.

When the review is finished, the camera opens and you record the marked positions again, the same
way as in `capture`. The old images are replaced only when the new ones are recorded, so stopping
early loses nothing.

## Train the detector

Run the training commands from the repository root. Desktop uses `own-cards`, `classic-cards`
and `classic-cards-2`. Android and web share a smaller detector trained on those three datasets
plus `phone-cards`.

Generate the upright and upside-down copies after recording or re-capturing images. Training on
both orientations helps the detector use the underline to tell a 6 from a 9. Each image and its
rotated copy stay in the same split.

```bash
for dataset in own-cards phone-cards classic-cards classic-cards-2; do
  uv run python scripts/add_upside_down_images.py \
    --dataset "datasets/$dataset" --output "datasets/$dataset-both-ways"
done
```

Train the two detectors in the same shell so you can reuse `run_id` when checking and copying
the weights. `fliplr=0.0` turns off mirroring, and `degrees=15.0` lets the model see cards held
at an angle.

The dataset manifests in the commands below list the class names and image directories.
The full settings from the released training runs are in [training/phone.yaml](training/phone.yaml)
and [training/desktop.yaml](training/desktop.yaml). The training photographs stay local.

```bash
run_id=$(date +%Y%m%d-%H%M%S)

uv run yolo detect train data=datasets/own-and-classic-cards.yaml model=yolo26s.pt \
  epochs=100 imgsz=640 fliplr=0.0 degrees=15.0 project="$PWD/runs/detect" name="desktop-$run_id"

uv run yolo detect train data=datasets/all-cards-both-ways.yaml model=yolo26n.pt \
  epochs=100 imgsz=640 fliplr=0.0 degrees=15.0 project="$PWD/runs/detect" name="phone-$run_id"
```

If you started with just `own-cards`, generate its rotated copy with
`uv run python scripts/add_upside_down_images.py` and use `data=datasets/own-cards-both-ways/data.yaml`
in the desktop command.

Before replacing weights, use the validation images to compare the current checkpoint with the
candidate. Pass each original dataset to `--dataset`. The script reads both orientations.

```bash
uv run python scripts/measure_rank_reading.py --dataset datasets/classic-cards-2 \
  --weights weights/own-cards.pt
uv run python scripts/measure_rank_reading.py --dataset datasets/classic-cards-2 \
  --weights "runs/detect/desktop-$run_id/weights/best.pt"
```

When you are happy with the checkpoints, install the desktop weights and export the shared
Android and web model to `mobile/assets/models/own-cards.onnx`. Rebuild the app for each target
to include the new model.

```bash
mkdir -p weights &&
  cp "runs/detect/desktop-$run_id/weights/best.pt" weights/own-cards.pt &&
  cp "runs/detect/phone-$run_id/weights/best.pt" weights/phone-cards.pt &&
  uv run --group export python scripts/export_mobile_model.py --weights weights/phone-cards.pt
```

The images collected in games with `--collect` are trained on like the recorded ones. The
measuring counts them apart, under "Collected in games": they are cards that the weights of
that time read wrongly or unsurely, so old weights do badly on them, and new weights should do
better.

`*.pt` files are ignored by git. To try other weights
without replacing these, add `--weights path/to/best.pt` to the commands below.

The detector does not learn color, so the default color augmentation is fine.

## Run

On a live camera feed (press `q` to quit):

```bash
uv run innersight camera
```

When a card has been in view for a few frames, its color and rank are spoken in English, for
example "red seven" or "wild draw four". A card held with its back to the camera is spoken as
"card back". The card is spoken again only after it changes or leaves
the picture. Add `--mute` to turn speech off.

The first run downloads the Pocket TTS model, about 225 MB, from Hugging Face. The voice is set
by `VOICE` in [speech.py](src/innersight/speech.py); each Pocket TTS voice has its own licence,
listed at [kyutai/tts-voices](https://huggingface.co/kyutai/tts-voices).

On one image, printing the cards and saving an annotated copy:

```bash
uv run innersight image hand.jpg --output annotated.jpg
```

## Play the guessing game

Guess the card you hold while blindfolded, then tell the game how the guess went:

```bash
uv run innersight game --cards 10
```

`--cards` is how many cards the session has. Everything is spoken, so you can play without
seeing the screen:

1. Hold the card up to the camera. The voice says "Card ready" when it sees the front, without
   saying which card it is. If you hold up the back, it says "Back side. Turn the card". If the
   card is too big to fit in the picture, the voice adds "Too close"; move it back a little.
   If the card sticks out of the picture and cannot be read, the voice says which way to move
   it, such as "Move left".
2. Guess, then press `SPACE`. The voice reads the card. If the detector reads another card and
   is surer of it within 5 seconds of the first reading, for instance when you hold the card
   closer, the voice says "Correction" and the new card, and you answer again. Before the card
   is read aloud, such a reading replaces it without a word, and an arrow key only gets
   "Reveal the card first". With no card held up, it gets "Hold up a card first".
3. Answer with the arrow keys. The voice says what each key means, so you can press several;
   the last one counts.

   | Key   | Answer      |
   | ----- | ----------- |
   | Up    | both right  |
   | Left  | color right |
   | Right | rank right  |
   | Down  | miss        |

4. Press `SPACE` again to lock in the answer, then take the card away and hold up the next one.
   The voice says "Next card", or "Last card" when one card is left.

After the last card the voice says "Session finished" and a result board shows the count of
every answer and every card. Add `--speak-result` to have the voice say the counts too. Each card is shown with a picture cut from the camera frame it was read
in, so you can check that the detector read it correctly. `Q` ends the session early. Every round is added to `logs/guesses.csv`
with the card the detector read and how sure it was; `--log` chooses another file.

### Collect the cards that were read wrongly

The cards the detector gets wrong in a game are the ones it most needs to train on. Add
`--collect` to go through the rounds once more when you close the result board:

```bash
uv run innersight game --cards 10 --collect
```

Each round is shown as the camera frame it was read in, with the card outlined and the true
card in the banner, which starts at what the detector read.

- `Up` and `Down` step through the ranks, `Left` and `Right` through the colors.
- `SPACE` saves the frame as a training example of the true card.
- `S` skips the round, `B` goes back one round, and `Q`, or closing the window, finishes.

Skip a round where the outline does not fit the card. The examples are written into
`datasets/own-cards`; `--dataset` chooses another directory. One example in five goes to the
validation images, so you can tell afterwards whether new weights read these cards better. A
card the detector does not see at all starts no round, so it cannot be collected this way.

### Fetch the cards collected in the app

The app keeps no pictures. When collecting is turned on there, it sends each frame you mark to
the inbox on your own server ([server/README.md](server/README.md) tells how to run one). Fetch
them to this computer with the pull token of the inbox:

```bash
INNERSIGHT_PULL_TOKEN=... uv run innersight pull --server https://inbox.example.com
```

Every example is shown first, in the same window as after a desktop game, with the true card
that was set in the app. `SPACE` saves it, the arrow keys change the true card, and `S`
discards it. An example leaves the server once it is saved or discarded; quitting with `Q`
leaves the rest there for the next time. `--no-review` saves all of them without showing them.

The examples are written into `datasets/phone-cards`, the dataset the detector in the app is
trained on; `--dataset` chooses another. `--limit` is how many are fetched at most, 50 if left
out.

In the phone app, choose the number of cards and press Start game. Swipe up, left, right or
down for the same answers as the arrow keys, and double-tap where the desktop has `SPACE`: once
to hear the card, and again to lock in. The phone also buzzes when a card settles in view, once
for the front and twice for the back. Its result board shows
the same pictures of the cards. To have the voice say the counts, turn on "Say the result when a
game is finished" under Advanced.

To collect the misread cards in the app, turn on "Collect misread cards" under Advanced and
enter the address and the upload token of your inbox ([server/README.md](server/README.md)).
On the result board, tap a card the model read wrongly, set the true card with the color and
rank chips, and press Send. The whole camera frame goes to your server and nothing is stored on
the phone; a frame that is not sent is gone when you leave the result board. Fetch what you
sent with `innersight pull`, as described above.

## Publish the web app

The current web app is public on GitHub Pages. [Play InnerSight](https://morre95.github.io/InnerSight/)

1. Make sure `mobile/assets/models/own-cards.onnx` exists. If it is missing, follow the
   model export steps under [Train the detector](#train-the-detector).
2. Follow the [release build instructions](mobile/README.md#release-source-and-model-weights)
   to build the site with a link to its matching source and weights.

3. Copy the contents of `mobile/build/web/` to the root of the `gh-pages` branch and keep the
   `.nojekyll` file there. Commit and push that branch to GitHub.

GitHub Pages deploys automatically after the push. The published site includes the ONNX model
as a downloadable asset.

## Calibrate the colors

The hue ranges and thresholds in [color.py](src/innersight/color.py) are tuned for one webcam in
a room lit mostly by a monitor, so adjust them to your own deck, camera and lighting. Measure
how well the colors are read on the images you recorded with `innersight capture`, before and
after a change:

```bash
uv run python scripts/measure_color_reading.py
```

It prints, for every true color, how many cards were read right and what the others were read
as. A number or action card with no single dominant color is
outlined in gray as `unknown` and is not announced until its color can be read, so hold it
closer or in better light.

## Development

```bash
uv run pytest
```

```bash
uv run ruff check
```

```bash
uv run ruff format --check
```

## Licence

Copyright © 2026 Erik Morén. InnerSight is free software licensed under the
[GNU Affero General Public License, version 3 only](LICENSE) (`AGPL-3.0-only`).
You can use, modify, and redistribute it under those terms. It comes without warranty.

The Android and web apps include a fine-tuned [Ultralytics YOLO26n](https://docs.ultralytics.com/models/yolo26/)
card detector. Its exported ONNX model carries the upstream AGPL-3.0 notice.
Other third-party software and assets retain their respective licences.

Open **Source and licenses** on the app's home screen for the source link and licence texts.
See [Release source and model weights](mobile/README.md#release-source-and-model-weights)
for how to distribute the source and model files for a particular build.
