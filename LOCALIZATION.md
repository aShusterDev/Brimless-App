# Brimless Localization Status

Brimless follows macOS's native per-app language setting (**System Settings → General → Language & Region → Applications**). There is no separate in-app language picker.

## Bundled Locales

| Locale | Language | Direction | Review Status | File |
| --- | --- | --- | --- | --- |
| `en` | English | LTR | Base / Verified | `Sources/Brimless/Resources/en.lproj/Localizable.strings` |
| `ru` | Russian (Русский) | LTR | Wave 1 — Ready for maintainer review (`@aShusterDev`) | `Sources/Brimless/Resources/ru.lproj/Localizable.strings` |
| `he` | Hebrew (עברית) | **RTL** | Wave 1 — Ready for maintainer review (`@aShusterDev`) | `Sources/Brimless/Resources/he.lproj/Localizable.strings` |

*(Wave 2 packs — Spanish, French, German, Brazilian Portuguese, and Japanese — are added in the next commit and marked for native community review.)*

## RTL Spot-Check Instructions (Hebrew)

To preview Brimless in Hebrew RTL without changing your entire Mac's system language:

1. **System Settings (recommended for installed `/Applications/Brimless.app`):**
   - Open **System Settings → General → Language & Region → Applications**.
   - Click **+**, choose **Brimless**, and select **Hebrew (עברית)** (or **Russian (Русский)**).
   - Relaunch Brimless.
2. **Terminal launch flag (fast developer check on any local build):**
   ```bash
   /Applications/Brimless.app/Contents/MacOS/Brimless -AppleLanguages "(he)" -AppleTextDirection YES -NSForceRightToLeftWritingDirection YES
   ```
3. **What to verify in Hebrew RTL:**
   - Sidebar appears on the right; collapse/expand toggle mirrors properly; collapsed dot badges sit cleanly inside icons.
   - Expandable chevrons in **Quick Scan** and **System Junk** point left when collapsed and rotate smoothly downward when expanded.
   - External-link arrows (`arrow.up.right`) in **Startup Items**, **Settings**, and the **Menu Bar** mirror cleanly.
   - Filesystem paths (`~/Library/...`, `/Applications/...`) and version arrows (`v2.0.0 → v2.0.1`) stay left-to-right isolated and readable.
   - Help popovers (`?`), **Big Files** folder pills, **Cleanup History** Put Back pills, and the **Menu Bar** popover align cleanly with zero text clipping.
