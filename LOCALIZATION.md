# Brimless Localization Status

Brimless follows macOS's native per-app language setting (**System Settings → General → Language & Region → Applications**). There is no separate in-app language picker.

## Bundled Locales (8 Total)

| Wave | Locale | Language | Direction | Review Status | File |
| --- | --- | --- | --- | --- | --- |
| Base | `en` | English | LTR | Verified (base) | `Sources/Brimless/Resources/en.lproj/Localizable.strings` |
| Wave 1 | `ru` | Russian (Русский) | LTR | Ready for maintainer line-by-line review (`@aShusterDev`) | `Sources/Brimless/Resources/ru.lproj/Localizable.strings` |
| Wave 1 | `he` | Hebrew (עברית) | **RTL** | Ready for maintainer line-by-line review (`@aShusterDev`) | `Sources/Brimless/Resources/he.lproj/Localizable.strings` |
| Wave 2 | `es` | Spanish (Español) | LTR | Machine-translated — awaiting native review | `Sources/Brimless/Resources/es.lproj/Localizable.strings` |
| Wave 2 | `fr` | French (Français) | LTR | Machine-translated — awaiting native review | `Sources/Brimless/Resources/fr.lproj/Localizable.strings` |
| Wave 2 | `de` | German (Deutsch) | LTR | Machine-translated — awaiting native review | `Sources/Brimless/Resources/de.lproj/Localizable.strings` |
| Wave 2 | `pt-BR` | Portuguese (Português do Brasil) | LTR | Machine-translated — awaiting native review | `Sources/Brimless/Resources/pt-BR.lproj/Localizable.strings` |
| Wave 2 | `ja` | Japanese (日本語) | LTR | Machine-translated — awaiting native review | `Sources/Brimless/Resources/ja.lproj/Localizable.strings` |

## RTL Spot-Check Instructions (Hebrew)

To preview Brimless in Hebrew RTL (or Russian, or any bundled locale) without changing your Mac's system language:

1. **System Settings (recommended for installed `/Applications/Brimless.app`):**
   - Open **System Settings → General → Language & Region → Applications**.
   - Click **+**, pick **Brimless**, and choose **Hebrew (עברית)** (or **Russian (Русский)**).
   - Relaunch Brimless.
2. **Terminal launch flags (instant check on any built `.app` bundle):**
   ```bash
   # Hebrew RTL
   /Applications/Brimless.app/Contents/MacOS/Brimless -AppleLanguages "(he)" -AppleTextDirection YES -NSForceRightToLeftWritingDirection YES

   # Russian
   /Applications/Brimless.app/Contents/MacOS/Brimless -AppleLanguages "(ru)"
   ```
3. **Checklist to verify in Hebrew RTL:**
   - Sidebar sits on the right; collapse/expand icon mirrors cleanly; collapsed amber/mint dot indicators sit inside icon bounds.
   - Expandable chevrons in **Quick Scan** and **System Junk** point left when collapsed and point down when expanded.
   - External-link arrows (`arrow.up.right`) in **Startup Items**, **Settings**, **Update Sheet**, and **Menu Bar** mirror cleanly.
   - Filesystem paths (`~/Library/...`, `/Applications/...`) in **Big Files** and **Cleanup History**, plus version transitions (`v2.0.0 → v2.0.1`), remain left-to-right isolated.
   - Help popovers (`?`), **Big Files** folder pills, **Cleanup History** restore pills, and the **Menu Bar** popover align cleanly without clipping.
