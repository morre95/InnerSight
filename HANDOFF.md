# InnerSight handoff

Updated 2026-12-13 after [v0.1.7](https://github.com/morre95/InnerSight/releases/tag/v0.1.7).

## Release status

- Source tag `v0.1.7` points to `97b2aca`. Pages commit `6de69b6` serves the
  [main app](https://morre95.github.io/InnerSight/) and
  [classic app](https://morre95.github.io/InnerSight/classic/). Both served the
  verified Tilt model at release. No deployment work is pending.
- All 506 release tests passed, including 280 desktop and training tests,
  58 server tests and 168 Flutter tests. Run Flutter tests from `mobile/` in a full checkout.
  One test reads [the shared example](server/contract/example.json).
- Android testing used the separate Tilt and Theta builds. The final v0.1.7
  APK passed signature and model checks locally. Installation of that build
  on a phone is unconfirmed. Keep debug-signed APKs private.

## Continuing the work

Use Tilt as the baseline. The [experiment report](mobile/docs/theta.md)
explains the model choice and the limits of the simulated rotation tests.
Theta remains an optional experiment. The [training guide](training/README.md)
covers the model files, evaluation and rollback to v0.1.6.

For the next phone check, try a blurry upside-down green 0 and yellow cards
under warm white light. Record wrong spoken names separately from silence
and gray outlines. Four frames of the green 0 were read as 1 in validation,
but both color classifiers marked the color unknown, so the app would skip
the card name. Check the [camera-specific color decision](docs/adr/0001-color-reading-is-tuned-per-camera.md)
before adjusting thresholds.

Before upgrading Flutter, review the Material import deprecations and the
Android Kotlin plugin warnings for `flutter_onnxruntime` and `flutter_tts`.
See [mobile build instructions](mobile/README.md) for signing and web builds.

## Suggested skills

- `diagnosing-bugs` to reproduce a reported reading or camera failure.
- `tdd` to cover a confirmed regression in training, export or detection.
- `code-review` to check changes across the desktop and Flutter clients.
