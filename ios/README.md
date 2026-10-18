# Coordinate Lab for iOS

Coordinate Lab is a focused Apple Maps location-simulation tool written from a blank SwiftUI project for iPhone.

## Included

- Traditional Chinese interface and app name
- Single-point simulation by tapping the map or searching Apple Maps
- Search results with resolved coordinates
- Apple Maps place and address search
- Apple Maps driving routes
- Device-level location simulation through a paired local developer connection
- Direct WGS 84 latitude/longitude input for all simulation endpoints
- Background location mode with automatic reconnection when iOS wakes the app
- LocalDevVPN route and pairing-file readiness checks
- Adjustable 1–100 km/h speed while running
- Pause and resume from the current position
- Optional gentle speed variation
- Advisory cooldown timer capsule
- Local route-completion notification
- Compact 320 × 50 point AdMob banner fixed below the app controls
- Google consent flow and an in-app advertising privacy-options entry point when required

The cooldown reminder is calculated automatically. For displacements of at least 100 metres, the app compares a plausible travel time at 100 km/h with 15% of Apple Maps' expected trip time, rounds upward to a full minute, and caps the reminder at two hours. It is informational and is not a guarantee about any third-party service.

## Required companion setup

- Install and connect the separate LocalDevVPN app on the iPhone.
- Connect each iPhone to the Mac by USB, trust the Mac, enable Developer Mode, and use the patched iLoader build to place that iPhone's own `pairingFile.plist` into **座標實驗室**.
- Pairing files are device-specific. Never copy one iPhone's file to another iPhone and never publish or send the file to anyone.
- The app checks the LocalDevVPN route at `10.7.0.1:49152`. Wi-Fi is not required when the VPN route remains available over cellular.

The app does not contain LocalDevVPN or iLoader. They remain separate tools. A mounted and compatible Apple Developer Disk Image may also be required by the device's iOS version before developer location services become available.

For the most reliable background operation, choose **Always** when iOS asks for location access and keep LocalDevVPN connected. iOS can suspend or terminate any app for system reasons, and force-quitting the app disables background relaunch until it is opened again; no App Store app can guarantee permanent execution.

See [DEVICE_SETUP.md](DEVICE_SETUP.md) for the per-device and multi-device setup procedure.

## Deliberately excluded

- Embedded VPN or VPN configuration installation
- JIT, process inspection, scripts, device logs, and profiles
- StikDebug source code, assets, Git history, and binary libraries
- Copyleft third-party dependencies

## Build

Open `CoordinateLab.xcodeproj`, select the `CoordinateLab` target, choose your own Apple Developer Team, and replace `com.example.CoordinateLab` with a unique bundle identifier.

The project requires iOS 17 or later and Xcode 16 or later. The included device protocol library was built for iPhone arm64 only.

The project resolves Google Mobile Ads through Swift Package Manager. Debug builds always use Google's official test banner unit (`ca-app-pub-3940256099942544/2435281174`). Release builds use the production banner unit configured for Coordinate Lab. Never click production ads while testing.

## AdMob release checklist

- Publish and activate the required privacy message in AdMob **Privacy & messaging**. The app contains the UMP flow, but the message itself is managed in the AdMob console.
- Complete App Store Connect's App Privacy answers using the data types declared by the exact Google Mobile Ads SDK version included in the archive.
- Add and verify `app-ads.txt` on the developer website associated with the App Store listing.
- Test only a Debug build or a registered test device. Do not tap live ads in a Release build.
- Recheck Google's current SKAdNetwork identifier list and AdMob policies before every App Store release.

## License

This repository is proprietary. See [LICENSE.md](LICENSE.md). Apple and Google SDK components are governed separately by their applicable agreements. Third-party components are recorded in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
