<div align="center">

<a href="https://github.com/thewyattbrocato/spooky-view-mac/releases/latest">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark.svg">
  <img src="docs/images/hero-light.svg" alt="Spooky View for Mac: the Spooky View ghost icon, the tagline &quot;See through your windows. Keep working in them.&quot; and a Download for macOS button" width="100%">
</picture>
</a>

[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-3a7d44)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-555)](#install)
[![Latest release](https://img.shields.io/github/v/release/thewyattbrocato/spooky-view-mac?label=release)](https://github.com/thewyattbrocato/spooky-view-mac/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/thewyattbrocato/spooky-view-mac/total?label=downloads)](https://github.com/thewyattbrocato/spooky-view-mac/releases)

**[⬇ Download SpookyView-1.0.1.dmg](https://github.com/thewyattbrocato/spooky-view-mac/releases/latest)** · Apple silicon and Intel · macOS 14 Sonoma or later

</div>

Spooky View for Mac makes the windows of other apps see-through. Pick an app (or
all apps), choose how transparent its windows should be, and keep working: you can
still click and type in them as usual. It lives in the menu bar as a small ghost.

> **Credit.** This is an unofficial Mac port of
> [Spooky View for Windows](https://github.com/littletijn/spooky-view) by
> **Martijn van Antwerpen**. The idea, the design, the ghost icon and the original
> program are his. He did not make this port and does not support it.

- **Free and open source**, under the GNU General Public License v3.0 or later
  ([LICENSE](LICENSE), [NOTICE](NOTICE)). **No warranty** of any kind.
- **Not signed by Apple**, so the first launch needs **Open Anyway** (step 3 below).

## Highlights

| | |
|---|---|
| **See-through windows** | Set 10–100 % opacity per app, per window, or for all other apps. Full transparency is an opt-in setting. |
| **Keep working** | Clicks, typing and scrolling still go to the real window. |
| **Active vs. inactive** | Optionally give inactive windows their own opacity. |
| **Always on top** | Per app or window: a floating live copy stays above everything. |
| **Hotkeys** | Off by default; all use Control + Option (see [shortcuts](#keyboard-shortcuts)). |
| **Menu bar only** | A small ghost in the menu bar: Open…, Settings…, Pause, Quit. Optional start at login. |
| **English and Dutch** | The interface follows your macOS language. |
| **Open source** | GPL-3.0-or-later; the DMG also contains the complete source. |

## Screenshots

These are the app's own windows, rendered by its built-in `--self-test` mode with default settings (no
screen-recording permission was needed), once in the light and once in the dark macOS
appearance; GitHub shows the one that matches your theme.

| Setup | Welcome | Settings |
|---|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/app-setup-dark.png"><img src="docs/images/app-setup-light.png" alt="Setup window: lists of apps and windows, an Enable transparency checkbox and sliders for active and inactive window opacity"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/app-welcome-dark.png"><img src="docs/images/app-welcome-light.png" alt="Welcome window showing the menu bar ghost and the two permissions with Grant buttons"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/app-settings-dark.png"><img src="docs/images/app-settings-light.png" alt="Settings window with checkboxes for login, updates, full transparency, hotkeys and restore on pause, and the hotkey list"></picture> |

## Download

**[Download SpookyView-1.0.1.dmg](https://github.com/thewyattbrocato/spooky-view-mac/releases/latest)**
from the latest release.

Requirements: macOS 14 Sonoma or later, on Apple silicon or Intel (one universal app).

## Install

### If macOS says it cannot check the app for malware

Spooky View is a free, open source hobby port, so it is **not notarized by Apple**: that needs a paid
Apple Developer membership, which this project does not have. The app is not hidden or modified; macOS
simply cannot check it and shows a warning on the first launch. Either fix below allows it, and you
only need one of them:

1. **Open Anyway (no Terminal).** Open **System Settings › Privacy & Security**, scroll down to the
   message about "SpookyView", click **Open Anyway** and confirm with your password.
2. **One line in Terminal.** After you have copied the app to Applications, run this to remove the
   download quarantine flag, then open the app normally:

   ```sh
   xattr -dr com.apple.quarantine /Applications/SpookyView.app
   ```

### How to install

**Option 1: Homebrew (coming with the tap).** Once the `thewyattbrocato/homebrew-tap`
tap is published, this will be the one-line install:

```sh
brew install --cask thewyattbrocato/tap/spooky-view
```

The tap does not exist yet, so this command does not work today. The cask is already
in this repository ([packaging/homebrew](packaging/homebrew)). It does not
skip the Gatekeeper prompt: the app is not notarized, so steps 3 to 5 below still apply.

**Option 2: Download the DMG** (works today):

| # | Step |
|---|---|
| **1** | **Drag to Applications.** Open `SpookyView-1.0.1.dmg` and drag **SpookyView** to **Applications**. |
| **2** | **Open it.** Open SpookyView from Applications. macOS refuses because the app is not signed by Apple; click **Done**. |
| **3** | **Open Anyway.** Open **System Settings › Privacy & Security**, scroll down to the message about "SpookyView", click **Open Anyway** and confirm with your password. |
| **4** | **Grant two permissions.** The welcome window's **Grant…** buttons open the right place in System Settings › Privacy & Security.<br>• **Screen & System Audio Recording**: required. Turn on **Spooky View for Mac** (add it with **+** from Applications if it is not listed).<br>• **Accessibility**: recommended. Needed for the hotkeys and for window-type rules. |
| **5** | **Quit and reopen.** Menu bar ghost › Quit, then open the app again. macOS applies the screen recording permission only to a fresh launch. |

Then click the ghost › **Open…**, select **[All other apps]** or add an app, tick
**Enable transparency** and move the slider.

The disk image also holds `LICENSE.txt`, `NOTICE.txt`, this README and the complete
source code (`Source/SpookyView-<version>-source.tar.gz`).

## Keyboard shortcuts

Hotkeys are off by default: turn them on in Settings › **Enable hotkeys**. All use **Control + Option**.

| Shortcut | Action |
|---|---|
| ⌃⌥T | Enable or disable transparency |
| ⌃⌥↑ / ⌃⌥↓ | Increase / reduce transparency (active window) |
| ⌃⌥← / ⌃⌥→ | Increase / reduce transparency (inactive windows) |
| ⌃⌥B | Enable or disable the separate inactive value |
| ⌃⌥= | Enable or disable always on top |

## FAQ

**Why does macOS show the screen recording indicator?**
To see what is behind a window, the app captures the screen with Apple's ScreenCaptureKit. macOS shows its recording indicator in the menu bar while any window is transparent, and may ask now and then whether the app may keep recording. The capture is only used to draw the overlay, and the source code is here for you to check.

**macOS says it cannot check the app for malware. What do I do?**
The app is free and not notarized by Apple (notarization needs a paid Apple Developer membership), so macOS cannot check it. Either open **System Settings › Privacy & Security**, scroll down and click **Open Anyway**, or, after copying the app to Applications, run `xattr -dr com.apple.quarantine /Applications/SpookyView.app` in Terminal and open the app again.

**Why do I need Open Anyway?**
The app is only ad-hoc signed, not signed or notarized by Apple, so Gatekeeper blocks the first launch. **Open Anyway** (step 3) is the normal macOS way to allow it. You can read and build the complete source yourself.

**Apple silicon or Intel?**
Both. The release is a universal app (arm64 and x86_64) for macOS 14 or later.

**I installed a new version and the permissions stopped working.**
macOS ties both permissions to this exact build. Remove the old entries with **−** in System Settings › Privacy & Security and grant them again.

**The welcome window says Accessibility is "Not granted", but it is switched on in System Settings.**
The app is only ad-hoc signed, so macOS can keep a switched-on entry that belongs to an earlier install and no longer matches this build. The switch looks on, but macOS does not trust this copy. The app checks Accessibility with a real call, not only the system flag, so it shows **Not granted** when the permission does not actually work. Click **Repair…** in the welcome window. It removes only this app's Accessibility entry (it runs `tccutil reset Accessibility org.spookyviewformac.SpookyView`) and asks macOS again. Switch the new entry on, then quit and reopen the app. If Screen & System Audio Recording shows **Not granted** while it is on, quit and reopen the app first; if that does not help, remove the entry with **−**, add the app again, and reopen it. The **Grant Permissions…** menu item disappears once both checks pass.

**How do I uninstall?**
Choose Quit from the menu bar ghost, delete SpookyView from Applications, and remove its entries under Screen & System Audio Recording and Accessibility. Optionally delete its settings file, `~/Library/Preferences/org.spookyviewformac.SpookyView.plist`.

## License

Spooky View: Copyright (c) 2022 Martijn van Antwerpen. macOS port: Copyright (c) 2026
Spooky View for Mac contributors. Licensed under the GNU General Public License v3.0
or later, with NO WARRANTY. See [LICENSE](LICENSE) and [NOTICE](NOTICE). Anyone who
distributes the app must also offer the complete source, as the DMG does.

## Build

```sh
scripts/build.sh   # tests, universal app, icons, ad-hoc signature, DMG
scripts/test.sh    # unit tests only
```
