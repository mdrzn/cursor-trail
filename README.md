# <a href="https://github.com/mdrzn/cursor-trail/releases"><img align="right" height="20" src="https://img.shields.io/github/downloads/mdrzn/cursor-trail/total?color=2ea44f" alt="Release downloads"></a> <a href="README.it.md" title="Italiano"><img align="right" width="22" height="22" src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ee-1f1f9.png?v8" alt="IT"></a><a href="README.md" title="English"><img align="right" width="22" height="22" src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ec-1f1e7.png?v8" alt="EN"></a>&nbsp; CursorTrail

CursorTrail adds motion blur, ghost cursors, fading lines and click indicators to the macOS pointer.

**[Download CursorTrail for Mac](https://github.com/mdrzn/cursor-trail/releases/latest/download/CursorTrail.zip)** · macOS 14+ · Apple Silicon and Intel

<table>
<tr><td width="43%" align="center">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/palette-dark.png"><img src="docs/palette-light.png" width="100%" alt="CursorTrail menu bar controls with a live preview"></picture>
</td><td width="57%" align="center">
<strong>Motion blur</strong><br>
<img src="docs/motion.gif" width="100%" alt="Motion blur follows the shape of the pointer path"><br>
<strong>Click indicators</strong><br>
<img src="docs/clicks.gif" width="100%" alt="Halo and pulses for left, right and double clicks">
</td></tr>
</table>

| Ghosts | Line |
|---|---|
| ![Ghosts](docs/fantasmi.gif) | ![Line](docs/linea.gif) |
| **Tinted ghosts** | **Animated rainbow** |
| ![Tinted ghosts](docs/fantasmi-colorati.gif) | ![Rainbow](docs/arcobaleno.gif) |

## Quick controls

Left-click the menu bar icon for a live preview and quick controls. Right-click for the classic menu. Settings are available in Italian and English.

- **Motion Blur** samples the recent pointer path. Exposure sets how long the trace lasts. Strength controls opacity and the length cap prevents long streaks after a fast movement.
- **Ghosts** can follow the system cursor. Each sample retains its image and hot spot. Switch off Follow cursor for the classic arrow.
- **Presets** include Motion Blur, Windhawk Classic, Rainbow, Minimal, Neon and Presentation. The plus button saves a copy. Import and export appearance presets as JSON in Settings → Clicks. App rules and shortcuts stay on your Mac.
- **Clicks** controls the two click colors, double-click pulse, drag highlight, halo and optional double-Control locator.
- **Rules** lets you pause for a selected app, assign it a preset or pause in detected full-screen sessions. New app rules start disabled for that app. Change the dropdown to pick a preset.
- **Effects** includes adaptive frame rate and a 30 FPS battery cap.

## Install

1. Download the ZIP above, unzip it and move CursorTrail to Applications. Quit any previous copy first.
2. Open the app. If macOS blocks it, dismiss the alert. If you trust the download, open System Settings → Privacy & Security, scroll to Security and click **Open Anyway**. Authenticate and confirm **Open**. This build is ad hoc signed and has no Apple notarization.
3. Click the menu bar icon to choose a preset. Right-click for shortcuts.

Homebrew users can install with `brew install --cask mdrzn/tap/cursortrail`.

## Automatic updates

Versions before 0.2.0 need a one-time manual upgrade. Sparkle checks GitHub daily and verifies the feed and archive signatures. Open Settings → General to change preferences or check now.

CursorTrail can now restart to install a verified update after 30 seconds without keyboard or mouse input, once the palette and settings are closed. Turn off idle restart to install on quit, or disable automatic downloads to review updates first.

## Build and release

Use the Xcode Command Line Tools and run `./build.sh` in a fresh checkout. The first build downloads the pinned Sparkle SDK and verifies its SHA-256 checksum. Run `bash tests/check.sh` for the rendering tests. Use `./make-gifs.sh` (requires ffmpeg) and `./make-screenshots.sh` to regenerate the demos off screen.

Maintainers should commit the new `VERSION` first. Run `./prepare-release.sh` with the original signing key in Keychain under `local.cursortrail`. Publish both `CursorTrail.zip` and `appcast.xml` from `dist/vX.Y.Z` together in the latest stable GitHub release tagged `vX.Y.Z`. Keep the private key backed up securely outside the repository.

## Limitations

- Dynamic cursor sampling uses AppKit’s deprecated NSCursor.currentSystem. Changes are sampled up to 30 times per second while moving. Custom cursors and hidden pointers can be reported incorrectly, particularly in games. Use per-app exclusions in those cases.
- Cursor exclusions use standard AppKit shapes. The full-screen rule relies on system presentation options and can miss apps with custom window management.
- The trail is drawn in an overlay just below the real cursor.

## Credits

Made by [mdrzn](https://github.com/mdrzn).

Inspired by the [Cursor Trail](https://windhawk.net/mods/cursor-trail) mod for Windhawk by [Ulrizza](https://github.com/Ulrizza) (MIT). CursorTrail is an independent reimplementation for macOS; default values follow the original mod.

## License

GPL-3.0-or-later, see [LICENSE](LICENSE).
