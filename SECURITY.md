# Security Policy

## Supported version

Security fixes are made on the latest revision of the `main` branch. Older builds and third-party IPA files are not supported.

## Reporting a vulnerability

Use GitHub's **Security → Report a vulnerability** flow when private vulnerability reporting is available. Otherwise, open a minimal public issue asking a maintainer to establish a private contact channel; do not publish the sensitive details.

Never send or attach:

- pairing files or their contents;
- Apple IDs, device identifiers, private keys, certificates, or provisioning profiles;
- complete device logs;
- an IPA signed by a personal or organization certificate.

Provide sanitized reproduction steps, iOS and Xcode versions, the network type (Wi-Fi or cellular), and only the smallest redacted log excerpt needed to demonstrate the problem.

## Security model

Coordinate Lab does not include analytics or telemetry. Pairing material is stored locally with iOS file protection and is excluded from backup. Developer Disk Images are revision-pinned and SHA-256 verified. Git ignore rules cover common pairing, signing, key, and log formats.

The app still relies on LocalDevVPN (or an equivalent loopback tunnel), Apple's Remote Pairing services, and the precompiled `StikDebug/idevice/libidevice_ffi.a` library. These components remain outside the complete independent audit boundary. Review the known limitations in [README.md](README.md) before using the app with a sensitive device or account.
