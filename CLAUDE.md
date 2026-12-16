# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

InnerSight recognizes the UNO card held up to a camera and says it aloud. There are two
implementations of the same pipeline that must be kept in step:

- `src/innersight/` — Python CLI for a desktop webcam (OpenCV window, ONNX Runtime, Pocket TTS).
- `mobile/` — Flutter Android app (ONNX Runtime, `flutter_tts`). It is a port of the Python
  logic; several Dart classes are documented as a "direct port" of a named Python class.

## Commands

Python (run from the repository root, managed with `uv`):

```bash
uv sync
uv run pytest                                   # all tests
uv run pytest tests/test_guessing.py            # one file
uv run pytest tests/test_guessing.py::test_says_which_answer_was_given   # one test
uv run ruff check
uv run ruff format --check
```

The ruff commands also cover `server/`. Its tests run from there: `cd server && uv run pytest`.

Running the app (needs `mobile/assets/models/card.onnx`, which is not in git):

```bash
uv run innersight camera            # read cards aloud; --mute for no speech
uv run innersight game --cards 10   # blindfolded guessing game
uv run innersight image hand.jpg --output annotated.jpg
uv run innersight capture           # record a training dataset
uv run innersight review            # review and re-capture recordings
```

Flutter (run from `mobile/`):

```bash
flutter analyze
flutter test
flutter test test/guessing_test.dart
flutter test --plain-name "swipeOutcome"        # tests whose name contains this
```

`flutter analyze` reports a `deprecated_member_use` info for every `package:flutter/material.dart`
import; those are known and not caused by your change. Do not run `dart format` over the whole of
`mobile/`: existing files are not formatted with it, so it rewrites files you did not touch.
Format only the files you edit.

Training and exporting the single-card network (see `training/README.md`):

```bash
uv run python -m training.train --dataset datasets/own-cards --output runs/cards
uv run python scripts/measure_rank_reading.py --weights runs/cards/card.onnx
```

Training starts with random weights. Only guided captures are included by default.
Keep game and inbox examples opt-in because their boxes come from the detector that
made the reading. Rotating by half a turn without mirroring helps distinguish 6 from 9.

Measuring the color reading on the recorded dataset (the file names hold the true colors); run
it before and after any change to `color.py`:

```bash
uv run python scripts/measure_color_reading.py
```

The phone's color reading has its own measuring, of the Dart code and on the phone images; run
it from `mobile/` before and after any change to `color_classifier.dart`:

```bash
dart run tool/measure_color_reading.dart
```

## Architecture

### Recognition pipeline (both implementations)

1. A **detector** finds one card and reads its **rank**. Classes are ranks only
   (`RANKS` in `cards.py`), never colors.
2. **Color** is read separately by HSV hue analysis of the middle of the detection box
   (`color.py` / `color_classifier.dart`). Back and wild ranks skip this and get a fixed color
   (`recognition.py`). When no single color dominates, the color is `UNKNOWN`.
3. `CardWatcher` (`announcement.py` / `announcer.dart`) reports a card once it has been the
   surest card for `STABLE_FRAME_COUNT` frames in a row, and again only after it changes or
   leaves. `CardAnnouncer` speaks what the watcher reports. The watcher leaves out frames
   where the color is `UNKNOWN`, so a card such as "unknown 5" is never announced or guessed.
4. A card whose box is as tall or as wide as the frame is flagged `is_too_close`
   (`recognition.py`). `CardWatcher` reports that too once it has settled, and both the announcer
   and the guessing session say "Too close". A new phrase cuts off the one being spoken, so the
   warning repeats the name of the card (`with_warning`).
5. A card whose box reaches one edge of the frame is cut off there and gets a `needed_move`
   (`CardMove`, `recognition.py`): the way to move it into view, in the player's own left and
   right. The frame is not mirrored, so with a camera facing the player its left is the
   player's right; the phone passes `isFacingPlayer`, the desktop webcam always faces the
   player. The watcher reports the move only while the card cannot be told (its color is
   `UNKNOWN`, or its reading keeps changing), as a card that is told needs no move. It is then
   said like the "Too close" warning. A card that is too close has no needed move.

Consequences worth knowing:

- "Confidence" is the detector's confidence in the **rank**. The color has no confidence value.
- `RANKS` is in class-id order and is written into recorded label files. New ranks go last;
  reordering silently relabels an existing dataset.
- `SPOKEN_RANKS` must cover every rank (a test enforces it).

### The Python/mobile contract

`python -m training.train` writes `card.onnx` (one box and rank scores) and
`model_config.json` from the Python constants (`RANKS`, `WILD_RANKS`, `BACK_RANK`,
`SPOKEN_RANKS`). Install both files in `mobile/assets/models/`. The app reads ranks and spoken wording from that config, so a change to those
constants needs a re-export. `ModelConfig.defaults()` and `defaultSpokenRanks` in
`mobile/lib/src/cards.dart` are hand-written copies used as fallbacks and in tests; update them
too. The `.onnx` file is ignored by git, the config is not.

Logic that exists on both sides (watcher, announcer, guessing session, spoken names) should be
changed on both sides in the same change, with the matching test. The color reading is the
exception: the hue ranges and thresholds in `color.py` and `color_classifier.dart` are each
tuned for their own camera and differ on purpose. Both remove the tint of the light first
(`docs/adr/0001-color-reading-is-tuned-per-camera.md`).

### Guessing game

`GuessingSession` (`guessing.py` / `guessing.dart`) is the whole game as a state machine with an
injected `say` callback and no I/O. A round starts when the front of a card settles in view. The
player must be able to guess with the card in place, so the voice only says "Card ready" and
the name is held back until the player asks for it. `advance` is the one control for that: the
first call reads the card aloud, the next locks in. Answers count only after the card is read
aloud; before that an answer is not spoken, and the player is told to hold up a card or to reveal the
one that is ready.
The player gives any number of answers, the last one counts. While a round is open, another
reading replaces its card only if it settles within `CORRECTION_SECONDS` of the first reading
and the detector is surer of it. Before the card is read aloud that happens without a word;
after, it is spoken and drops the answer given so far. Otherwise other cards that come into
view are ignored. The back of a card starts no round; the player is told to turn the card.
Nothing said before the card is read aloud may name it, the "Too close" warning and the move
of a card cut off at an edge included. The
session takes its clock as a parameter, so tests control the time. The player is blindfolded,
so every state change must be spoken.

The Dart session also takes a `buzz` callback and gives it the side that settled
(`buzzer.dart`: one buzz for the front, two for the back). The Python session has none, as a
desktop cannot be felt.

The input layers are thin: `game.py` maps arrow keys and `SPACE` to the session and appends each
locked round to a CSV through `GuessLog`; `game_screen.dart` maps swipes (`swipeOutcome`) and a
double-tap. The banner of both hides the card until it is read aloud; the outline drawn on the
preview still shows its name. The phone has no file log; its result board shows the same data.

The session holds no images. `observe` returns the card of the round when it starts or is
corrected; the input layer keeps the frame that card was read in for every locked round. On
the desktop that is the whole frame (`RoundFrame` in `game.py`). On the phone it is the card
cropped from it, and the whole frame as well (`RoundFrame` in `card_picture.dart`) only while
collecting is turned on, as the web app is public and a frame is far larger than a crop. The
result board shows the card beside the round. The frames are kept in memory only.

### Color game

The app has a second game, which needs no camera and no card model; the desktop has no port
of it. A *figure* is what one screen shows: a color that fills it, with or without a shape in
the middle. `ColorGameSession` (`color_game.dart`) is the whole game as a state machine with an
injected `say` callback and `Random`, like `GuessingSession`. Every round is played with all
the figures of the session (`figuresOf` pairs every chosen color with every chosen shape, so
two figures can share a color). The voice asks for one figure, the player goes through the
figures on the screen and locks in the one being shown. The figures get a new order for every
round. Going through them, the voice says only the number of the figure, never its name: the
player must tell the figure from the screen alone. Locking in says how it went and asks for the
next figure in one phrase, as a new phrase cuts off the one being spoken.

`ColorGameSetupScreen` chooses the rounds, colors and shapes and is opened from the home
screen without waiting for the card model. `ColorGameScreen` shows the figure (`FigureView`)
over the whole screen and draws nothing on top of it; the screen is not dimmed, as its color is
what the player is to tell. `SwipeSurface` (`swipe_surface.dart`) is the playing surface under
both games: `GameControls` turns its swipes into answers of the guessing game, the color game
turns a swipe from right to left into the next figure. The arrow keys of the color game go the
other way round from its swipes (`onArrowKey`), so the right arrow key goes on.

`tool/color_game_phrases.dart` lists what the color game can say for
`scripts/export_web_speech.py`. A phrase without a recorded clip is said by the browser's own
voice.

### Collecting misread cards

With `game --collect`, `CollectSession` (`collection.py`) goes through the rounds after the
result board. The user sets the true card of a round with the arrow keys (`TrueCardPicker`)
and saves or skips it. The session only returns decisions; `save_collected` writes them, so
deciding again on a round cannot leave two files. A collected example is the whole frame,
labeled with the true rank and the detector's own box, and named `<color>_<rank>_<key>`. The
key (`game_<session start>_r<round>`) alone decides the split: one in `VALIDATION_ONE_IN` is
held back for validation. A correction is something else: a surer reading replacing the card
of a round during play.

The phone app stores no pictures. It uploads collected examples to the inbox in `server/`, a
FastAPI project of its own with its own lockfile and tests (`cd server && uv run pytest`), so
the server installs nothing of the detector. The inbox treats rank and color as plain words and
does not know the label format. `innersight pull` (`inbox.py`) lists the examples, shows each
in a `CollectSession` that starts at the card set in the app, writes the saved ones with
`save_collected`, and deletes from the server what was saved or discarded. The field names on
the wire are pinned by `server/contract/example.json`, which the inbox, `tests/test_inbox.py`
and a Dart test each read; change the three together.

In the app, collecting is set under Advanced (`CollectSettings`, kept in the preferences through
`CollectSettingsStore`). With it on, `HomeScreen` gives `GameScreen` an `ExampleUploader`, and
the game keeps the frames in a `RoundCollector`, which also knows how far each upload has come.
On the result board a tap on a round opens `TrueCardScreen`; the phone sets the true card with
chips, so it has no port of `TrueCardPicker`, only the shared rule `fixedColor`. Uploads are PNG
made with `dart:ui`, so a frame is not compressed twice. `HomeScreen` takes the settings store
as a parameter and the uploader takes its HTTP client, so no test needs the network.

### Python conventions that are easy to miss

- Interactive loops take `frames` (an iterator) and `show` (a callable that displays a frame and
  returns the pressed key) as parameters. Tests drive them with `ScriptedWindow` and a repeated
  black frame from `tests/fakes.py`; no test opens a camera or window. Keep new loops in this
  shape.
- `show_frame` returns a one-byte key code, which cannot tell arrow keys from letters.
  `show_frame_for_key_code` returns the full `waitKeyEx` code and is what the game uses. Arrow
  codes differ by platform (`live_view.py`).
- Failures meant for the user are subclasses of `InnerSightError` (`errors.py`); `cli.main`
  prints them without a traceback.
- `speech.py` is imported lazily inside `cli.py` because loading the TTS model is slow. Keep it
  out of module-level imports of anything the other commands use.
- A banner has room for exactly `BANNER_LINE_COUNT` (4) lines (`banner.py`).
- Test names are sentences describing behavior (`test_does_not_lock_in_before_a_card_is_read`).
- Ruff line length is 100.

### Mobile structure

`HomeScreen` loads the detector once when the app starts, keeps it for as long as the app runs,
and passes it with its config to the screens. So a screen has the spoken ranks from the start.
The minimum confidence is passed with every `detect` call, never stored in the shared detector.
It is set on the home screen, under Advanced, and applies to both screens. `HomeScreen` takes
the model loader as a parameter, so its tests need no ONNX runtime.

`CardCameraView` (`card_camera_view.dart`) owns the camera and the preview with card outlines,
and reports each recognized frame through `onCards`. It is given the detector and does not
dispose it. Screens wrap it and decide what to do with the cards: `CameraRecognitionScreen`
announces them, `GameScreen` feeds a `GuessingSession`. Screens reach `switchCamera()` through
a `GlobalKey<CardCameraViewState>`. Switching the camera resets nothing: a round keeps its card
and answer.

Camera open, switch and dispose calls are serialized through one queue in `CardCameraView`, and
the camera is suspended only on `paused`, not `inactive`, because the permission dialog triggers
`inactive`. Both are fixes for real CameraX crashes; preserve them when editing that file.
`test/card_camera_view_test.dart` guards both with a fake camera placed under the plugin
(`CameraPlatform.instance`). Closing a camera waits for the real event loop, so those tests
let it run with `tester.runAsync` between frames.

The app is locked to portrait. `frame_prep.dart` rotates the sensor image upright and letterboxes
it; detection boxes are in upright-frame pixels.

## Data that stays local

`datasets/`, `runs/`, `logs/`, `*.pt` and the `.onnx` model are ignored by git. The dataset
images show the user and their room. The intended use is one card held up to the camera at a
time, trained on the user's own deck.
