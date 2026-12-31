# Kodo Drop

Kodo Drop is an offline-first file sharing app for Android, iOS/iPadOS, macOS, Windows, and Linux.

## Features

- Direct TCP file transfer over local Wi-Fi, LAN, or mobile hotspot networks
- Bonjour discovery for iOS and other platforms, with UDP fallback on Android and desktop and stale-device cleanup
- Manual IPv4 and port connection
- QR connection payload generation and scanning
- SHA-256 transfer verification
- Receiver-side save location selection on Android, Linux, and Windows; iOS/iPadOS saves received files in the app's Documents folder, available through Files
- Transfer history stored locally
- Native Android Wi-Fi Direct peer discovery and connection APIs

On iOS/iPadOS and macOS, allow Kodo Drop to access the local network when
prompted so Bonjour discovery can find nearby devices.
For automatic discovery on iOS/iPadOS, other devices must also run a version
that advertises the Kodo Drop Bonjour service.

## Run

```bash
flutter pub get
flutter run
```

## App icons

The launcher icons for Android, iOS/iPadOS, macOS, Windows, and Linux are generated from `logo.png` in the project root. To regenerate them after changing the source image, run:

```bash
dart run icons_launcher:create
```

## Network ports

- TCP file transfer: `4040`
- UDP discovery fallback on Android and desktop: `4041`

File transfers do not require an internet connection.
# KodoDrop
