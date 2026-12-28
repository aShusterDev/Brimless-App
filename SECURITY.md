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

1. **Never requires Full Disk Access.** Brimless operates within standard user-accessible locations and never scans Mail, Safari, or Photos. Personal folders (Downloads, Documents, Desktop) sit behind an explicit opt-in bar in Big Files and are never auto-selected or included in Quick Scan.
2. **Trash-first deletion with local Put Back.** Everything Brimless removes moves to the macOS Trash via `FileManager.trashItem` (or Finder recycle for protected `/Applications` bundles) so you can put it back. Local Cleanup History is stored at `~/Library/Application Support/Brimless/cleanup-history.json` (`0600`, auto-pruned at 90 days or 500 items, clearable in Settings). Nothing is permanently deleted except when you explicitly empty the Trash inside Brimless, which always requires confirmation.
3. **Hard-blocked paths & narrow opt-in guards.** `/System`, `/Library`, `/usr`, `/private`, `/Volumes`, Apple built-in apps (`com.apple.*`), Brimless itself (`com.brimless.mac`), Keychains, dotfiles, project `node_modules`, `~/.npm` root, `~/.cargo/bin`, `~/.gradle` root, and symlink escapes at any depth are blocked fail-closed. Scoped opt-in Developer Caches are confined to 8 specific cache subdirectories and excluded from Quick Scan.
4. **Zero telemetry or accounts.** No analytics, no crash-reporting SDKs, no tracking identifiers, and no user accounts. Every outbound network call is documented on the [Privacy Page](https://ashusterdev.github.io/Brimless-App/privacy.html).
5. **Zero entitlements under Hardened Runtime.** Release builds ship with Hardened Runtime enabled and zero special entitlements.

## Release & Update Integrity (`v2.0` Standard)

Starting with **Brimless `v2.0.0`** (the first notarized release — pre-`2.0` builds were ad-hoc signed during early development), every official release follows this verification chain:

- **Apple Developer ID signing & Apple notarization** with Hardened Runtime, verified via `codesign --verify --deep --strict`, `xcrun stapler validate`, and `spctl -a -vv`.
- **Sparkle 2 EdDSA update verification** with `SUVerifyUpdateBeforeExtraction = true` and `SURequireSignedFeed = true`. Both the release archive and `appcast.xml` feed are EdDSA-signed; the public verification key is committed in `scripts/SparklePublicKey.txt` so anyone can confirm the key inside the shipped `.app` matches this repository.
- **Published SHA-256 checksums** (`checksums.txt`) attached to every GitHub Release.
