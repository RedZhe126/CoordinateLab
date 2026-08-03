# Coordinate Lab

<p align="center">
  <img width="180" height="180" src="/StikDebug/Assets.xcassets/CoordinateLab.appiconset/CoordinateLab-1024.png" alt="Coordinate Lab app icon">
</p>

Coordinate Lab is a security-hardened, location-only fork of [StephenDev0/StikDebug](https://github.com/StephenDev0/StikDebug). It removes the unrelated JIT, process, script, profile, and console interfaces and gives the app a new name, icon, and focused SwiftUI interface.

> This project is intended for development and testing on devices you own or are authorized to test. Location simulation may violate third-party service rules. The cooldown display is advisory only and cannot prevent an account restriction.

## Features

- Apple Maps place search, coordinates, route geometry, and route alternatives through MapKit.
- Adjustable movement speed from 1–100 km/h, including changes while a simulation is running.
- Pause and resume from the current simulated position.
- Optional gentle speed variation and approximate maneuver slowdowns.
- Advisory cooldown capsule before choosing another simulated destination.
- Local notification when a simulation finishes.
- Wi-Fi and cellular path monitoring, tunnel re-establishment, and bounded connection retry.
- Local-only pairing-file storage with iOS file protection and backup exclusion.

## Requirements and limitations

- iPhone or iPad running iOS 17.4 or later.
- Xcode 16 or later and an Apple signing identity.
- A valid pairing file for the same device.
- A loopback tunnel such as LocalDevVPN. Coordinate Lab does **not** remove this requirement: the Remote Pairing service must remain reachable through the `10.7.0.1` VPN route.
- Cellular support depends on iOS Network Extension behavior, the carrier, and LocalDevVPN. It must be verified on a real device; some carrier/VPN combinations may still report “No route to host.”
- The realistic-speed option uses route maneuvers and smooth bounded variation. It is not live traffic data and does not know the actual traffic-light state.

## Build with Xcode

1. Clone the source:

   ```sh
   git clone https://github.com/RedZhe126/CoordinateLab.git
   cd CoordinateLab
   ```

2. Open `StikDebug.xcodeproj` in Xcode.
3. Select the **StikDebug** target, then choose your own Team under **Signing & Capabilities**.
4. Replace `com.example.CoordinateLab` with a bundle identifier unique to your Apple account.
5. Select your connected iPhone and press **Run**.
6. Import only the pairing file created for that iPhone, enable LocalDevVPN, then open the location simulator.

The internal Xcode target remains named `StikDebug` to preserve upstream project history; the installed app is displayed as **Coordinate Lab**.

## Privacy and security

- No analytics, advertising SDK, telemetry endpoint, or user-data upload is included.
- The pairing file stays in the app's Application Support directory, uses complete-unless-open file protection, and is excluded from device backups.
- Device-side diagnostic collection is limited to informational `idevice` output used for connection troubleshooting.
- Developer Disk Images are downloaded only from pinned revisions and checked against expected SHA-256 values before use.
- Pairing files, signing certificates, provisioning profiles, private keys, and logs are ignored by Git.

Never attach a pairing file, Apple ID, private key, provisioning profile, or complete device log to an issue. See [SECURITY.md](SECURITY.md) for safe reporting guidance.

### Remaining trust boundary

`StikDebug/idevice/libidevice_ffi.a` is a precompiled upstream library required for the Remote Pairing and location-simulation protocol. Removing it would break the main feature. This repository does not claim that the binary has been independently reproduced from source; security-sensitive users should audit or reproducibly rebuild the corresponding [idevice](https://github.com/jkcoxson/idevice) library before signing the app. This is the largest unresolved supply-chain risk in the source tree.

## Contributing

Keep changes focused on location simulation, privacy, reliability, and accessibility. Test connection changes on a physical iOS device over both Wi-Fi and cellular. Sanitise logs before opening an issue or pull request.

## Attribution and license

Coordinate Lab is based on [StikDebug](https://github.com/StephenDev0/StikDebug) by StephenDev0 and contributors. Original notices and Git history are retained; additional attribution is recorded in [NOTICE.md](NOTICE.md).

The complete project, including modifications, is distributed under the [GNU Affero General Public License v3.0](LICENSE). If you distribute or provide a modified version over a network, you must satisfy the corresponding-source requirements of the AGPL-3.0.

Apple and Apple Maps are trademarks of Apple Inc. This project is independent and is not endorsed by Apple.
