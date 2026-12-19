# InnerSight handoff

Updated 2026-12-19 after [v0.1.10](https://github.com/morre95/InnerSight/releases/tag/v0.1.10).

## Release status

- Source tag `v0.1.10` points to `21cd833`. It is the source of Google Play
  version 0.1.10 (10), and the release notes say so. The signed bundle was
  built from the tag with the link to the release. Its SHA-256 is
  `4417983e55d16c8452677d0bb4efd29ab5e31f10f20e9ba1221b0a1002031f1d`.
  Uploading it in Play Console is done by hand and was still to do when this
  was written. Version 0.1.9 (9) was used on Google Play without a tag.
- Pages commit `00d2313` still serves the v0.1.8 web build as the
  [main app](https://morre95.github.io/InnerSight/) and
  [classic app](https://morre95.github.io/InnerSight/classic/), and the
  privacy policy of 14 December. The app of v0.1.10 carries the policy of
  19 December, so the public copy is behind until
  `mobile/web/play-privacy.txt` is published there.
- All 566 release tests passed, including 280 desktop and training tests,
  58 server tests and 228 Flutter tests. Run Flutter tests from `mobile/` in a full checkout.
  One test reads [the shared example](server/contract/example.json).
- The release points new players to the first-card guide and gives the
  Google Play app a link for rating it. Widget tests cover both. Neither was
  tried on a phone, and the bundle was not installed on one.
- On this computer `flutter build appbundle --release` ends with "failed to
  strip debug symbols" after the bundle is written. The check that fails
  lists the bundle with the SDK's `apkanalyzer`, which cannot locate the
  build tools; why is not known. The bundle of v0.1.10 was checked directly
  instead: version, signature, debug symbol files, model files and policy.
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
