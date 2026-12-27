# Security Policy

## Reporting a Vulnerability

Please report security vulnerabilities **privately** using GitHub's Private Vulnerability Reporting flow:

- Go to the **Security** tab of `aShusterDev/Brimless-App` → **Advisories** → **Report a vulnerability** (https://github.com/aShusterDev/Brimless-App/security/advisories/new).

Please do **not** open a public GitHub issue for suspected security bugs (especially anything involving `SystemSafetyGuard`, file deletion paths, symlink handling, or update verification). We aim to acknowledge reports within 72 hours and publish a coordinated fix and advisory.

## Supported Versions

Only the **latest published release** receives security fixes.

| Version | Supported |
| --- | --- |
| Latest release (`2.0.x` once published) | Yes |
| Older `1.x` releases | No (please upgrade) |

## Hard Safety & Privacy Commitments

Brimless is designed around a small set of non-negotiable rules enforced in code (`Sources/Brimless/Utilities/SystemSafetyGuard.swift`):

1. **Never requires Full Disk Access.** Brimless operates within standard user-accessible locations. Personal folders (Desktop, Documents, Downloads) are only scanned when you explicitly ask and are never auto-selected.
2. **Trash-first deletion.** Everything Brimless removes moves to the macOS Trash via `FileManager.trashItem` so you can put it back. Nothing is permanently deleted except when you explicitly empty the Trash inside Brimless, which always requires confirmation.
3. **Hard-blocked paths.** `/System`, `/Library`, `/usr`, `/private`, `/Volumes`, Apple built-in apps (`com.apple.*`), Brimless itself (`com.brimless.mac`), Keychains, and symlink escapes outside allowed user locations are blocked fail-closed.
4. **Zero telemetry or accounts.** No analytics, no crash-reporting SDKs, no tracking identifiers, and no user accounts. Every outbound network call is documented on the [Privacy Page](https://ashusterdev.github.io/Brimless-App/privacy.html).
5. **Zero entitlements under Hardened Runtime.** Release builds ship with Hardened Runtime enabled and zero special entitlements.

## Release & Update Integrity (`v2.0` Standard)

Starting with **Brimless `v2.0.0`** (the first notarized release — pre-`2.0` builds were ad-hoc signed during early development), every official release follows this verification chain:

- **Apple Developer ID signing & Apple notarization** with Hardened Runtime, verified via `codesign --verify --deep --strict`, `xcrun stapler validate`, and `spctl -a -vv`.
- **Sparkle 2 EdDSA update verification** with `SUVerifyUpdateBeforeExtraction = true` and `SURequireSignedFeed = true`. Both the release archive and `appcast.xml` feed are EdDSA-signed; the public verification key is committed in `scripts/SparklePublicKey.txt` so anyone can confirm the key inside the shipped `.app` matches this repository.
- **Published SHA-256 checksums** (`checksums.txt`) attached to every GitHub Release.
