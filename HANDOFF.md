# InnerSight handoff

Updated 2026-12-16 after [v0.1.8](https://github.com/morre95/InnerSight/releases/tag/v0.1.8).

## Release status

- Source tag `v0.1.8` points to `9ea715e`. Pages commit `00d2313` serves the
  [main app](https://morre95.github.io/InnerSight/) and
  [classic app](https://morre95.github.io/InnerSight/classic/). Both served the
  v0.1.8 build at release, with the Tilt model of v0.1.7 unchanged. No
  deployment work is pending.
- All 560 release tests passed, including 280 desktop and training tests,
  58 server tests and 222 Flutter tests. Run Flutter tests from `mobile/` in a full checkout.
  One test reads [the shared example](server/contract/example.json).
- The release adds the color game. Tests cover its session, controls and
  screens, and every phrase it can say has a recorded clip for the browser.
  At release only the home screen had been loaded in a browser. The game had
  not been played on a phone or in a browser, and the new clips had not been
  listened to.
- No Android build was part of v0.1.8. The v0.1.7 APK passed signature and
  model checks locally. Installation of that build on a phone is unconfirmed.
  Keep debug-signed APKs private.

## Continuing the work

Use Tilt as the baseline. The [experiment report](mobile/docs/theta.md)
explains the model choice and the limits of the simulated rotation tests.
Theta remains an optional experiment. The [training guide](training/README.md)
covers the model files, evaluation and rollback to v0.1.6.

Play the color game on a phone and in a browser, with and without shapes, and
listen to the recorded voice for names that are cut short or unclear. The app
does not keep the screen awake, so note whether it dims during a round.

For the next phone check of the cards, try a blurry upside-down green 0 and
yellow cards under warm white light. Record wrong spoken names separately from
silence and gray outlines. Four frames of the green 0 were read as 1 in
validation, but both color classifiers marked the color unknown, so the app
would skip the card name. Check the [camera-specific color decision](docs/adr/0001-color-reading-is-tuned-per-camera.md)
before adjusting thresholds.

Before upgrading Flutter, review the Material import deprecations and the
Android Kotlin plugin warnings for `flutter_onnxruntime` and `flutter_tts`.
See [mobile build instructions](mobile/README.md) for signing and web builds.
The root of `gh-pages` also holds `play-privacy.txt`, the public privacy
policy, which the web build does not produce. Carry it over when publishing.

## Suggested skills

- `diagnosing-bugs` to reproduce a reported reading or camera failure.
- `tdd` to cover a confirmed regression in training, export or detection.
- `code-review` to check changes across the desktop and Flutter clients.
