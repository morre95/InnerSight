# InnerSight on Google Play

## English listing

**App name**  
InnerSight

**Short description**  
Guess real cards, then hear their colors and numbers spoken aloud.

**Full description**

Play a guessing game with a real deck of UNO cards. Draw a card without looking, make your guess, then hold the card toward your phone’s camera. Double-tap to hear what InnerSight recognized. Swipe to record whether you guessed the color, the number, both, or neither.

Start with the spoken first-card guide. It helps you position a familiar card, check the sound, and try one practice guess. When you’re ready, choose how many cards to play. At the end, review your guesses and see the cards from that session.

InnerSight reads cards on your phone. The recognition model comes with the app, and the camera pictures stay on your device. For offline speech, choose a downloaded voice in Android’s text-to-speech settings.

InnerSight is free and open source. It has no ads, in-app purchases, or account requirement. You’ll need physical cards and a phone with a camera. InnerSight is an independent project with no affiliation with the makers of UNO.

## Play Console details

| Field | Value |
| --- | --- |
| Package name | `com.innersight.innersight_mobile` |
| Support email | contact@morencv.se |
| Privacy policy | https://morre95.github.io/InnerSight/play-privacy.txt |
| Price | Free |
| Suggested category | Game → Card |
| Ads | No |
| App access | All features available without signing in |

Upload the app icon, feature graphic, and phone screenshots from the
[graphics folder](graphics/). The screenshots show the Android release.

### App content and Data safety

The release requests camera access when the player opens a camera activity. It
recognizes cards locally. The current session keeps pictures in memory for the
result board and discards them when the player leaves. The release has no
internet permission, frame upload, advertising SDK, analytics, or account
system. Display preferences stay on the device. Spoken instructions and card
names go to the player’s selected Android text-to-speech engine. An online
voice can use that engine’s own service. Players can open external store or
source links and can email support separately.

Use those facts when completing the Play Console declarations. Confirm the
target audience and content rating for the intended players. Review the
declarations again when adding an SDK or changing how the app handles data.
[Google Play Data safety guidance](https://support.google.com/googleplay/android-developer/answer/10787469)

### Instructions for reviewers and testers

1. Have a few colored UNO number cards ready in good light. The guided walkthrough is usable without a blindfold.
2. Tap **Guide me through my first card**, turn up media volume, tap **Open camera**, and grant camera access while using the app.
3. Hold a known card still with its face toward the camera. Listen for its name, remove it, then follow the spoken prompts for one unscored guess.
4. For a scored session, select **Start game** from the home screen. Make a guess, double-tap to hear the recognized card, swipe to rate the guess, and double-tap to confirm. Hold the play area to access the camera and session controls.
5. The camera preview is covered by default during a scored game. For a visible preview, open **Advanced** and turn off **Hide camera preview during games**.
6. Find the installed version, source, licenses, and privacy policy under **Advanced → About**.

### First internal release

1. Open InnerSight in Play Console. Under **Testing → Internal testing**, create a release. For the first upload, follow the Play App Signing setup to let Google generate and manage the app signing key. Keep your local upload key for future updates.
2. Upload the signed `.aab`. For this first test the expected version is **0.1.8 (8)**. Suggested release notes follow below.
3. Add testers to the internal track, review and roll out the internal release, then give your testers the opt-in link from the track’s **Testers** tab.
4. Before a wider release, test the spoken guidance, vibrations, camera switching and card recognition on a physical Android phone. Try an upside-down green zero, yellow cards under warm light, and a scene with no cards to check for false readings. Complete any closed testing or production-access steps shown for your developer account.

**Internal test release notes**

First Android test release. Try the spoken first-card guide, play a guessing game with your own cards, and review your results. Card recognition runs on your phone.

[Google Play internal testing instructions](https://support.google.com/googleplay/android-developer/answer/9845334)
