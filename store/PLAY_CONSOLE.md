# Play Console answers and checklist

## Before the first upload
1. Create the app in Play Console: name "BEEbetter: Private Journal", App, Free.
2. Turn on Play App Signing (the default). Upload `build/app/outputs/bundle/release/app-release.aab`.
3. The upload key is `~/.config/beebetter/upload.jks`. Its password is in `~/.config/beebetter/pass`.
   Back both up somewhere safe and offline. If they are lost, Google can reset the upload key, but only after a support request.
4. Publish `store/PRIVACY.md` at a public URL (like GitHub Pages) and paste that URL into App content > Privacy policy.
5. A new personal developer account must run a closed test with at least 12 testers for 14 days before production.

## App content
- Privacy policy: the URL from step 4.
- Ads: No ads.
- App access: All functionality is available without special access (no login).
- Content rating: questionnaire, category "Reference, News, or Educational"/"Utility". No violence, no user-to-user content, no sharing. The app mentions suicide only to show help lines.
- Target audience: 18 and over. This keeps the app out of the Families programme.
- News app: No.
- Health apps: tick "Mental and behavioural health" if asked, and state it is not a medical device.
- Government app: No. Financial features: None.

## Data safety
- Does the app collect or share user data? **No.**
  Google counts data as collected only when it leaves the device. BEEbetter keeps everything on the phone,
  and model downloads send no user data. Saving to a server of one's own is off until the user sets it up, and falls under
  Google's end-to-end encryption exemption: it is encrypted on the phone with a password only the user knows, so neither
  the developer nor the server can read it.
- Because nothing is collected, the encryption and deletion questions do not apply.

## Permissions to expect in review
- RECORD_AUDIO: voice notes, only while recording.
- POST_NOTIFICATIONS, RECEIVE_BOOT_COMPLETED: reminders that survive a restart.
- USE_BIOMETRIC: optional device unlock.
- INTERNET, ACCESS_NETWORK_STATE: transcription model downloads, and saving to the user's own server on Wi-Fi.
- No exact alarms, no location, no contacts, no storage permission, no foreground service.

## Store graphics
- Icon: `store/icon-512.png`.
- Feature graphic: `store/feature.png` (1024 x 500).
- Phone screenshots: `store/screens/*.png`.

## Each release
- Raise `version:` in `pubspec.yaml` (the number after `+` must always go up).
- `flutter build appbundle --release`.
