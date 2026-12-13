# InnerSight for Android and web

The Flutter app recognizes UNO cards and runs the guessing game on Android and
in the browser. Card recognition runs on the device, and camera frames stay
there, with one exception that is off unless you turn it on: with "Collect
misread cards" under Advanced, the frame of a round you choose on the result
board is sent to the server whose address you entered. The app stores no
pictures itself. Android bundles the model. The browser downloads it from the
site and loads ONNX Runtime Web from jsDelivr.

Choose **Guide me through my first card** on the home screen for a spoken
walkthrough. Start with a few colored UNO number cards. The guide helps you
check the camera and sound with a known card, then try one unscored guess.
To repeat a practice instruction, hold the screen in the Android app or press
**R** in the browser. **Start game** uses the card count and settings chosen on
the home screen. Games start with the camera preview covered by a black screen
and an ear icon. To see the live picture, open **Advanced** and turn off
**Hide camera preview during games** under the confidence slider. The app
remembers this choice. During an Android game, the icon at the top shows which
camera is active. Touch and hold the play area to switch cameras or end the
session. Choose **Keep playing** to dismiss the controls.

A gray outline means the app recognized the number or symbol but couldn't
tell the color. The confidence slider only affects the number or symbol.
If yellow looks green or the outline stays gray, try lighting the front of
the card evenly. Tilt it slightly to move glare off the white print in the
middle, which the app uses to judge the lighting.

## Run in a browser

Android, web and desktop all read one card at a time with the same network.
Place `card.onnx` and its matching `model_config.json` in `mobile/assets/models/`.
Use the files from the same release or [train the detector](../README.md#train-the-detector).
Run the app from `mobile/`.

```sh
flutter run -d chrome
```

Camera access requires browser permission and a secure context such as HTTPS
or localhost. The game prefers the front camera when the browser identifies it.
The web app plays bundled voice clips. If the spoken phrases change, regenerate
the clips from the repository root with `uv run python scripts/export_web_speech.py`.
The export uses Pocket TTS and `ffmpeg`. It also runs a Dart helper in
`mobile/` to include the guide's on-screen instructions in the recording.

## Release source and model weights

InnerSight and its new card model use the [MIT License](LICENSE). Keep the
copyright and license text with distributed copies, including standalone weights.
Third-party packages and assets keep their own terms. See the bundled
[ONNX Runtime license](assets/licenses/onnxruntime.txt) and
[speech credits](assets/licenses/speech.txt).

For a reproducible build, attach `card.onnx`, `model_config.json`, checksums
and the license to the matching release. The training checkpoint `card.pt` is
optional. Use a fresh build directory and verify the bundle contains only the
new detector. Keep camera frames, upload tokens and signing keys private.

From `mobile/` in the tagged checkout, set the source link before building.
For forks, use the public release URL of your own repository.

```sh
release_tag=$(git describe --tags --exact-match HEAD) &&
  source_url="https://github.com/morre95/InnerSight/releases/tag/$release_tag"
```

For Google Play, build with your release signing configuration.

```sh
flutter build appbundle --release --dart-define="INNERSIGHT_SOURCE_URL=${source_url:?set the release URL}"
```

### Build for GitHub Pages

For GitHub Pages, use the repository name and its exact casing for the base
path. For a site served at a domain root, use `/` instead.

```sh
flutter build web --base-href /InnerSight/ --no-web-resources-cdn \
  --dart-define="INNERSIGHT_SOURCE_URL=${source_url:?set the release URL}"
```

Open **Advanced** on the home screen and choose **Source and licenses** at the bottom.
Check that **Get the source code** opens the matching release and **View licenses**
includes InnerSight's MIT text. The source link defaults to the repository.

GitHub Pages serves the root of the `gh-pages` branch. Publish a clean build
with the repository's `LICENSE` and an empty `.nojekyll` file at the root.
Keep the [classic deck address](https://morre95.github.io/InnerSight/classic/)
working with the same app and model as the [main site](https://morre95.github.io/InnerSight/).
Use `/InnerSight/classic/` as its base path. Check both folders for obsolete
model files and omit local source maps before publishing.

The build requires the ONNX model, which is ignored by Git in the app source.
The published site serves the model as a downloadable asset.
