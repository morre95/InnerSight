# InnerSight for Android and web

The Flutter app recognizes UNO cards and runs the guessing game on Android and
in the browser. Card recognition runs on the device, and camera frames stay
there in the Google Play app. Web and development builds also offer an optional
**Collect misread cards** setting under Advanced. With this enabled, you can
choose a round on the results screen and send its frame to your own server.
Android bundles the model. The browser downloads it from the site and loads
ONNX Runtime Web from jsDelivr.

Choose **Guide me through my first card** on the home screen for a spoken
walkthrough. It is the highlighted button until you have opened it or started a
card game. Start with a few colored UNO number cards. The guide helps you
check the camera and sound with a known card, then try one unscored guess.
To repeat a practice instruction, hold the screen in the Android app or press
**R** in the browser. **Start game** uses the card count and settings chosen on
the home screen. Games start with the camera preview covered by a black screen
and an ear icon. To see the live picture, open **Advanced** and turn off
**Hide camera preview during games** under the confidence slider. The app
remembers this choice. During an Android game, the icon at the top shows which
camera is active. Touch and hold the play area to switch cameras or end the
session. Choose **Keep playing** to dismiss the controls.

**Color game** on the home screen needs no cards and no camera. Choose how many
rounds to play, which colors the screen can show, and which shapes, if any, are
drawn in the middle of it. The voice asks for a color, or for a color and a
shape, such as "Find blue star". Swipe left or right to change what the whole
screen shows, and double-tap when you believe it shows what was asked for.
Swipe up to hear it again. The voice says a number for every screen you swipe
to, never its color. Touch and hold to end the session. In the browser, use the
right and left arrow keys, Space and the up arrow key.

Open **Advanced → About** for the version, source code and licenses. The Google
Play build also includes an offline privacy policy and a link for rating
InnerSight on Google Play. In web and development builds, **Check for updates**
asks GitHub for the latest stable release when you tap it.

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
The export uses Pocket TTS and `ffmpeg`. It also runs Dart helpers in
`mobile/` to include the guide's on-screen instructions and the phrases of the
color game in the recording. A phrase without a clip is said by the browser's
own voice.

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

Use Flutter 3.47 or newer. About reads the version compiled into the app.
Before tagging, update `version` in `mobile/pubspec.yaml` and increment the
Android build number after `+`. Local builds use that version by default.
For releases, derive the build name and matching source link from the same
`vX.Y.Z` tag. Run these commands from `mobile/` in the tagged checkout.
For forks, use your own GitHub repository.

```sh
release_tag=$(git describe --tags --exact-match --match 'v[0-9]*' HEAD) &&
  build_name=${release_tag#v} &&
  source_url="https://github.com/morre95/InnerSight/releases/tag/$release_tag"
```

### Build for Google Play

The package name is `com.innersight.innersight_mobile`. Set up the private
upload keystore once. Keep the keystore and its passwords together in an
encrypted backup. Create a local `android/key.properties` file with the
following fields, using the existing upload key for subsequent releases.

```properties
storeFile=/absolute/path/to/upload.p12
storePassword=<keystore password>
keyAlias=upload
keyPassword=<upload key password>
```

The local properties file and keystore belong outside version control.
Run `flutter build appbundle --release` from `mobile/` to build the version
in `pubspec.yaml`. For a tagged release, pass the matching source URL with
`--dart-define="INNERSIGHT_SOURCE_URL=${source_url:?set the release URL}"`.
The signed bundle is written to
`build/app/outputs/bundle/release/app-release.aab`.

The Android release identifies itself as **Google Play build**. It bundles
the card model and privacy policy and omits the camera-frame upload feature.
The [store listing and tester instructions](play-store/README.md) include the
public policy URL and the steps for the first internal test.

### Build for GitHub Pages

For GitHub Pages, use the repository name and its exact casing for the base
path. For a site served at a domain root, use `/` instead.

```sh
flutter build web --base-href /InnerSight/ --no-web-resources-cdn \
  --build-name="${build_name:?set the release tag}" \
  --dart-define="INNERSIGHT_SOURCE_URL=${source_url:?set the release URL}"
```

In the web build, open **Advanced → About** and check that the version matches the tag and the dialog
says **Release build**. **Get the source code** should open the matching release
and **View licenses** should include InnerSight's MIT text. Without a matching
release link, About shows **Development build**. The source link defaults to
the repository.

GitHub Pages serves the root of the `gh-pages` branch. Publish a clean build
with the repository's `LICENSE` and an empty `.nojekyll` file at the root.
Keep the [classic deck address](https://morre95.github.io/InnerSight/classic/)
working with the same app and model as the [main site](https://morre95.github.io/InnerSight/).
Use `/InnerSight/classic/` as its base path. Check both folders for obsolete
model files and omit local source maps before publishing.

The build requires the ONNX model, which is ignored by Git in the app source.
The published site serves the model as a downloadable asset.
