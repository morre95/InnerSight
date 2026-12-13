# Does Theta improve the InnerSight CNN?

**InnerSight v0.1.7 uses the Tilt CNN.** Training with wider rotations and
boxes that cover rotated cards raised rank accuracy at a simulated 30° from
64.1% to 99.4%. Fine-tuning with Theta-200M added no consistent gain over
ordinary AdamW. The standard trainer and apps use no Theta dependencies.

The experiment started from v0.1.6 (`55e6ab5`) on December 13, 2026. In an
informal Android comparison, the tester preferred both candidates to v0.1.6
and noticed no clear difference between them. The selected ONNX file matches
the one in the Tilt test app byte for byte.

## Rank accuracy

Each cell counts correct ranks out of the number of views in the heading.
The standard set includes the original and upside-down views. The 30° inverted
column rotates each 30° view another 180°. Each tilt column includes both
directions. All 11 models rejected all 40 empty views at a confidence threshold
of 0.50.

| CNN | Standard / 2,370 | 15° / 348 | 30° / 348 | 30° inverted / 348 | 38° / 326 | 45° / 320 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| v0.1.6 | 2,369 | 347 | 223 | 217 | 57 | 9 |
| Tilt (v2) | 2,366 | 348 | 346 | 345 | 324 | 306 |
| AdamW 101 | 2,365 | 348 | 346 | 345 | 325 | 305 |
| AdamW 102 | 2,368 | 348 | 346 | 346 | 325 | 307 |
| AdamW 103 | 2,365 | 348 | 346 | 345 | 325 | 306 |
| Theta 101 | 2,365 | 348 | 346 | 345 | 325 | 304 |
| Theta 102 | 2,369 | 348 | 346 | 347 | 325 | 307 |
| Theta 103 | 2,364 | 348 | 346 | 344 | 325 | 305 |
| AdamW, matched time 101 | 2,366 | 348 | 346 | 345 | 324 | 305 |
| AdamW, matched time 102 | 2,365 | 348 | 346 | 345 | 325 | 306 |
| AdamW, matched time 103 | 2,366 | 348 | 346 | 345 | 325 | 306 |

At 30°, v0.1.6 missed 61 cards and gave 64 wrong ranks. Tilt found all 348
and gave two wrong ranks. The number of boxes with at least 0.50 overlap
(IoU) with the guide rose from 223 to 344. In an earlier check, bypassing
the locator and presence score recovered only 51 of the original 125 errors.
That was the reason to retrain both the locator and the reader.

Tilt's four standard mistakes all came from one blurry burst of an upside-down
green 0 read as 1. The single error in v0.1.6 was a 3 read as 5.
Theta 102 read four of those five frames correctly. We chose seed 102 for
the Theta test build after scoring all three seeds. Across seeds, Theta and
equal-step AdamW both averaged 2,366 correct standard ranks.

## Correct rank and color together

The replay used the shipped [Dart color classifier](../lib/src/color_classifier.dart)
for the phone photos and the Python classifier for the four other datasets.
It scored colored cards using each detector's predicted crop. Missing ranks
and unknown colors count against accuracy.

| Source and CNN | Standard | 30° | 45° |
| --- | ---: | ---: | ---: |
| Phone, v0.1.6 | 520 / 520 | 63 / 90 | 2 / 90 |
| Phone, Tilt | 520 / 520 | 89 / 90 | 86 / 90 |
| Phone, Theta 102 | 520 / 520 | 89 / 90 | 86 / 90 |
| Other, v0.1.6 | 1,584 / 1,690 | 140 / 232 | 7 / 208 |
| Other, Tilt | 1,579 / 1,690 | 200 / 232 | 164 / 208 |
| Other, Theta 102 | 1,579 / 1,690 | 200 / 232 | 165 / 208 |

All nine fine-tuned variants tied Tilt on these phone scores. For Tilt at 30°,
the only failure was an unknown color on a green 6. At 45°, the classifier
couldn't assign a color to that same card in either direction, and the reader
confused a blue 9 with a 6 and a red 7 with a 1. Tilt got all 130 standard
yellow phone views and all 24 yellow views at each of 30° and 45° right.
The replay didn't reproduce the specific warm-white lighting from the field test.

On standard views from the other datasets, v0.1.6 gave 11 wrong and 95 unread
results. Tilt gave 10 wrong and 101 unread results. This small regression is
worth checking when testing straight cards.

## What changed during training

1. **Tilt** used 6,025 guided training frames across the [five datasets](../../training/README.md).
   It trained from scratch for 100 epochs on an RTX 3090, using seed 42,
   batch size 96 and 320 × 320 inputs. The [v0.1.6 trainer](https://github.com/morre95/InnerSight/blob/v0.1.6/training/train.py)
   rotated up to 15° around upright and upside down. [Tilt](../../training/train.py) increased that to
   38°, expanded each target box to cover the four rotated corners, kept it
   in frame and filled exposed pixels with gray. This trial measured the
   combined effect of those changes.
2. **Fine-tuning** started from identical Tilt weights for each method and
   seed. Only the last convolution block and classifier in
   [`reader[8:]`](../../training/network.py) changed. The 150,163 trainable
   weights fit into 662 Theta tokens. The five required layer descriptions
   were embedded locally. We froze Theta-200M and used Adam at 0.003 to update
   84,736 latent values. We added the decoded differences to the original CNN
   weights and checked that the initial weights matched exactly. This adapts
   the [authors' training notebook](https://github.com/weightspacelabs/theta/blob/c9470aa79ac184383f16e84f5997c61d884c8668/notebooks/train.ipynb).
3. **Controls** used AdamW at 0.00015 on the same 384 augmented batches.
   We also continued AdamW to the elapsed time of the paired Theta run,
   reaching 1,688, 1,752 and 1,808 updates. Each pair had identical initial
   loss. We recalibrated the final BatchNorm layer on the same 32 training
   batches and checked the frozen layers before export. We tested one learning
   rate per method.

For 384 updates, median training time was 17.42 seconds with Theta and 3.82
seconds with AdamW, excluding setup, layer embeddings, calibration and export.
The [Theta paper's training experiment](https://weightspacelabs.ai/theta/)
measures steps to an accuracy target on a different task. Here we compared
validation scores at a fixed update count and at matched elapsed time.
The [Theta code](https://github.com/weightspacelabs/theta#license) and
[Theta-200M checkpoint](https://huggingface.co/weightspacelabs/theta-200M#license)
are MIT-licensed.

## Inference speed

Only the CNN runs in the app. Each exported ONNX model is about 2.76 MB.
Median inference rounded to 1.52 ms for all five tested exports. The 95th
percentile ranged from 1.58 to 1.68 ms. These are desktop CPU measurements.
They exclude camera capture, input preparation, decoding, color and speech.

We ran one ONNX Runtime session at a time with four threads on a Ryzen 7 5800X.
Each of five passes used 32 warm-ups and the same 290 phone frames. Model order
rotated each pass for 1,450 timed calls per export. We tested v0.1.6, Tilt and
the three seed 102 variants. We excluded an earlier interleaved timing run
that overlapped with other work.

## Limits and follow-up checks

The [ONNX detector](../../src/innersight/detector.py) processed 1,185 guided
validation photos and 20 empty photos twice each. For synthetic tilts, we
used the first frame from each of 237 card bursts, padded it to 320 × 320
and rotated it around the guide center. We excluded 63 photos where the
guide would clip at 15° or 30°. This left 174 photos in two directions.
We also excluded clipped views at 38° and 45°.

These are repeated development views. The same cameras, rooms and decks
appear in both splits. Rotating a photo rotates its background as well.

We replayed all 50 green 0 views across the five datasets. Tilt read all
40 ranks outside the blurry dataset correctly. Both the desktop and phone
color classifiers reported unknown on the blurry burst with either model.
The app skips those readings, so the four rank errors would not produce a
spoken 1 in that replay. A similar card under different lighting could still
be misread.

For a new field test, keep the phone still and turn the card itself from
straight to about 30° and 45° in each direction. Try daylight and warm white
light. Include yellow cards, a blurry upside-down green 0, green 6, blue 9,
red 7 and an empty hand. Track wrong readings, silences, false detections
and time to the first correct spoken reading separately.
