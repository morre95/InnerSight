# InnerSight

Hold up one UNO card at a time. InnerSight finds the card, reads its rank and says it
aloud. Desktop, Android and web share a small convolutional network trained from scratch.
Each platform reads the color separately using HSV analysis.

## Setup

```bash
uv sync
```

On Linux, speech also needs the PortAudio system library (`portaudio` on Arch, `libportaudio2`
on Debian and Ubuntu).

[Try the web app](https://morre95.github.io/InnerSight/) or download
[the v0.1.10 model files](https://github.com/morre95/InnerSight/releases/tag/v0.1.10).
For local recognition, place `card.onnx` and `model_config.json` together in
`mobile/assets/models/`. You can also [train the detector](#train-the-detector).
Recording and reviewing cards work without the model. Versions through v0.1.5
used a different output format and their weights are incompatible.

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

The result is about 1,700 labeled images in `datasets/own-cards`, with rank and box labels. One position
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

From the repository root, start with the original recordings. The training command
reads only the `train` split. The last position of each card stays in `valid`.
Images stay local. The network learns where a card is and how to read its rank
from a crop. It also learns to reject empty frames. During training, cards tilt
up to 38 degrees in either direction from upright or upside down. The trainer
keeps all four rotated corners inside the target box and the frame.

```bash
uv run python -m training.train --dataset datasets/own-cards --output runs/cards
uv run python scripts/measure_rank_reading.py --dataset datasets/own-cards \
  --weights runs/cards/card.onnx
```

Repeat `--dataset` for additional cameras or decks. For the [reference
run](training/README.md), use all five recording directories. The command keeps
the resized recordings in memory, uses CUDA when available and otherwise runs
on CPU. Use a smaller `--batch-size` if needed.

The output directory contains the training checkpoint `card.pt`, a standalone
`card.onnx` for all three platforms and `model_config.json` with the input size,
rank order and spoken names. Compare the candidate with your current model on
the same validation frames. The measurement script counts upright and upside-down
ranks, empty frames and collected examples separately. Try different rooms,
lighting and distances with the live camera before publishing.

```bash
uv run innersight camera --weights runs/cards/card.onnx
cp runs/cards/card.onnx runs/cards/model_config.json mobile/assets/models/
```

Rebuild the Flutter app after installing the pair. Keep other runs in their own
directories. By default training uses only guided recordings. To include reviewed
examples from games and the inbox, add `--include-collected`. These use boxes from
the detector that recorded them. Check the boxes and their origin before using
them in a release.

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

The Google Play app processes camera frames on the device. Web and development builds offer an optional collection setting. When it is turned on, it sends each frame you mark to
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

To collect misread cards in a web or development build, turn on "Collect misread cards" under Advanced and
enter the address and the upload token of your inbox ([server/README.md](server/README.md)).
On the result board, tap a card the model read wrongly, set the true card with the color and
rank chips, and press Send. The whole camera frame goes to your server and nothing is stored on
the phone; a frame that is not sent is gone when you leave the result board. Fetch what you
sent with `innersight pull`, as described above.

## Publish the web app

The current web app is public on GitHub Pages. [Play InnerSight](https://morre95.github.io/InnerSight/)

1. Make sure `mobile/assets/models/card.onnx` exists. If it is missing, follow the
   training steps under [Train the detector](#train-the-detector).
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

Copyright © 2026 Erik Morén. InnerSight's code and the card network trained here
are available under the [MIT License](LICENSE). Keep the copyright and license
notice with copies of the code and model. Older releases, including v0.1.5, retain
their original licenses. Third-party dependencies and assets, including voices,
retain their own terms.

Open **Advanced → About** on the home screen for the running version, source code
and licenses. The Google Play build includes the privacy policy and store link.
The web and development builds offer **Check for updates** through GitHub.
See [Release source and model weights](mobile/README.md#release-source-and-model-weights)
for how to distribute the source and model files for a particular build.
