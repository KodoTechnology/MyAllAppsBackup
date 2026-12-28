# Kodo Drop

Kodo Drop is an offline-first file sharing app for Android, macOS, Windows, and Linux.

## Features

- Direct TCP file transfer over local Wi-Fi, LAN, or mobile hotspot networks
- UDP broadcast discovery with stale-device cleanup
- Manual IPv4 and port connection
- QR connection payload generation and scanning
- SHA-256 transfer verification
- Receiver-side save location selection on Android, Linux, and Windows
- Transfer history stored locally
- Native Android Wi-Fi Direct peer discovery and connection APIs

## AdMob

Android interstitial ads are shown after a transfer is successfully completed.
An ad is shown only when a loaded ad is available; ads do not interrupt failed
or canceled transfers. Desktop builds do not request ads.

- Android app ID: `ca-app-pub-8883216754485619~2406771405`
- Interstitial ad unit ID: `ca-app-pub-8883216754485619/7912736184`

The app ID is configured in `android/app/src/main/AndroidManifest.xml`. The
Flutter integration uses the
[Google Mobile Ads Flutter plugin](https://pub.dev/packages/google_mobile_ads).
Debug builds use Google's interstitial test ad unit; release builds use the
production ad unit above.
See Google's guides for
[Flutter interstitial ads](https://developers.google.com/admob/flutter/interstitial)
and [Android app setup](https://developers.google.com/admob/android/quick-start).
Use Google's test ad units or a registered test device during development.

## Run

```bash
flutter pub get
flutter run
```

## App icons

The launcher icons for Android, macOS, Windows, and Linux are generated from `logo.png` in the project root. To regenerate them after changing the source image, run:

```bash
dart run icons_launcher:create
```

## Network ports

- TCP file transfer: `4040`
- UDP discovery: `4041`

File transfers do not require an internet connection; ad delivery does.
# KodoDrop
