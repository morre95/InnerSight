# InnerSight for Android and web

The Flutter app recognizes UNO cards and runs the guessing game on Android and
in the browser. Card recognition runs on the device, and camera frames stay
there, with one exception that is off unless you turn it on: with "Collect
misread cards" under Advanced, the frame of a round you choose on the result
board is sent to the server whose address you entered. The app stores no
pictures itself. The app downloads the model and loads ONNX Runtime Web from
jsDelivr.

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

## Run in a browser

Android and web share the same model. Follow [Train the detector](../README.md#train-the-detector)
to create `weights/phone-cards.pt`. From the repository root, export those weights if the
ONNX asset is missing or the checkpoint has changed.

```sh
uv run --group export python scripts/export_mobile_model.py --weights weights/phone-cards.pt
cd mobile
flutter run -d chrome
```

Camera access requires browser permission and a secure context such as HTTPS
or localhost. The game prefers the front camera when the browser identifies it.
The web app plays bundled voice clips. If the spoken phrases change, regenerate
the clips from the repository root with `uv run python scripts/export_web_speech.py`.
The export uses Pocket TTS and `ffmpeg`. It also runs a Dart helper in
`mobile/` to include the guide's on-screen instructions in the recording.

## Build for GitHub Pages

Run this from `mobile/`. Use the repository name and its exact casing in the
base path. For a site served at a domain root, use `/` instead.

```sh
flutter build web --base-href /InnerSight/ --no-web-resources-cdn
```

GitHub Pages serves the root of the `gh-pages` branch. To publish an update,
commit the contents of `build/web/` to that branch and keep the `.nojekyll`
file at its root. [Live site](https://morre95.github.io/InnerSight/)

The build requires the ONNX model, which is ignored by Git in the app source.
The published site serves the model as a downloadable asset.
