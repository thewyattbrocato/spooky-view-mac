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

**[⬇ Download SpookyView-1.1.0.dmg](https://github.com/thewyattbrocato/spooky-view-mac/releases/latest)** · Apple silicon and Intel · macOS 14 Sonoma or later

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

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/how-it-works-dark.svg">
  <img src="docs/images/how-it-works-light.svg" alt="Three steps: the real window sits on the desktop; a click-through overlay above it shows a copy of what is behind the window at strength 1 minus opacity; the result is a see-through window you can still click and type in." width="100%">
</picture>

More detail, including always-on-top, is in [How it works on a Mac](#how-it-works-on-a-mac) below.

## Highlights

| | |
|---|---|
| **See-through windows** | Set 10–100 % opacity per app, per window, or for all other apps. Full transparency is an opt-in setting. |
| **Keep working** | Clicks, typing and scrolling still go to the real window. |
| **Active vs. inactive** | Optionally give inactive windows their own opacity. |
| **Always on top** | Per app or window: a floating live copy stays above everything. |
| **Hotkeys** | Off by default; all use Control + Option + Command (see [shortcuts](#keyboard-shortcuts)). |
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

Screenshots of the live see-through effect are not included yet; see
[docs/screenshots](docs/screenshots/README.md).

## Download

**[Download SpookyView-1.1.0.dmg](https://github.com/thewyattbrocato/spooky-view-mac/releases/latest)**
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
in this repository ([packaging/homebrew](packaging/homebrew/README.md)). It does not
skip the Gatekeeper prompt: the app is not notarized, so steps 3 to 5 below still apply.

**Option 2: Download the DMG** (works today):

| # | Step |
|---|---|
| **1** | **Drag to Applications.** Open `SpookyView-1.1.0.dmg` and drag **SpookyView** to **Applications**. |
| **2** | **Open it.** Open SpookyView from Applications. macOS refuses because the app is not signed by Apple; click **Done**. |
| **3** | **Open Anyway.** Open **System Settings › Privacy & Security**, scroll down to the message about "SpookyView", click **Open Anyway** and confirm with your password. |
| **4** | **Grant two permissions.** The welcome window's **Grant…** buttons open the right place in System Settings › Privacy & Security.<br>• **Screen & System Audio Recording**: required. Turn on **Spooky View for Mac** (add it with **+** from Applications if it is not listed).<br>• **Accessibility**: recommended. Needed for the hotkeys and for window-type rules. |
| **5** | **Quit and reopen.** Menu bar ghost › Quit, then open the app again. macOS applies the screen recording permission only to a fresh launch. |

Then click the ghost › **Open…**, select **[All other apps]** or add an app, tick
**Enable transparency** and move the slider.

The disk image also holds `LICENSE.txt`, `NOTICE.txt`, this README and the complete
source code (`Source/SpookyView-<version>-source.tar.gz`).

## Updates

The app updates itself. Menu bar ghost › **Check for Updates…** asks right away; it also
checks in the background when it starts and then at most once a day.

- **How it finds an update.** One unauthenticated request to GitHub's public API,
  `https://api.github.com/repos/thewyattbrocato/spooky-view-mac/releases/latest`, plus the
  download itself. Nothing else is sent: no account, no identifier, no usage data; the
  only thing about the app in the request is its name and version in the User-Agent
  (`SpookyViewMac/1.1.0`). Pre-releases and drafts are ignored. If you are offline, GitHub
  is rate limiting or the answer is unusable, the background check stays silent and
  tries again later.
- **What you see.** When a newer version exists, **Update to <version>…** appears at the top
  of the menu and one alert is shown, once per version. Choose **Update Now** (or the menu
  item) to install it; **Later** keeps the menu item.
- **What one click does.** The app downloads `SpookyView-<version>.dmg` and its `.sha256`
  file from the release, refuses to go on if the SHA-256 does not match, mounts the disk
  image read-only, checks that the app inside has this app's bundle identifier and the
  announced version, copies it next to the installed app (usually in **Applications**),
  swaps the two in one atomic step, removes the `com.apple.quarantine` flag from the installed app (the download is made by the app itself, so it carries none, and this clears it in any case; otherwise macOS would block the ad-hoc signed app with "Apple cannot check it for malware"), unmounts and deletes the download, and reopens the
  app. The old copy is kept hidden beside it until the new one has started, so you are
  never left without an app. If anything fails before the swap, nothing has changed.
- **What this does and does not prove.** Updates come from this project's GitHub releases and are verified by checksum only; the checksum comes from the same release, so it catches corrupt downloads but is not a signature. The app is not Apple-notarized, and the updater clears the quarantine flag after the verified swap, so macOS does not re-check updated builds.
- **When it cannot replace the app.** If the folder is not writable (for example the app
  runs from a disk image or another user's folder), the app says so, opens the release page
  and can show the downloaded disk image in Finder, so you can drag the new app in yourself.
- **Turn it off.** Settings › **Do not check for updates automatically**. With it on, the app
  never contacts GitHub by itself; **Check for Updates…** still works when you ask.
- **Homebrew.** The cask declares `auto_updates true`, so `brew upgrade` leaves a
  self-updating app alone unless you use `brew upgrade --cask --greedy`. If this copy was
  installed with Homebrew, the update alert says so: `brew upgrade --cask spooky-view`
  works too. Either way you end up with the same app.
- **Permissions after an update.** The app is only ad-hoc signed, so macOS may treat the
  new build as a different app and drop its Accessibility or Screen Recording permission.
  This cannot be avoided without an Apple Developer ID signature. After an update the app
  checks both permissions; if either is missing it opens the welcome window with the
  **Grant…** buttons and the **Repair…** button for Accessibility (see the FAQ below). If both
  are still granted, nothing is shown.

How the install swap is tested by hand: [docs/update-test-plan.md](docs/update-test-plan.md).

## Keyboard shortcuts

Hotkeys are off by default: turn them on in Settings › **Enable hotkeys**. All use **Control + Option + Command**.

| Shortcut | Action |
|---|---|
| ⌃⌥⌘T | Enable or disable transparency |
| ⌃⌥⌘↑ / ⌃⌥⌘↓ | Increase / reduce transparency (active window) |
| ⌃⌥⌘V / ⌃⌥⌘N | Increase / reduce transparency (inactive windows) |
| ⌃⌥⌘B | Enable or disable the separate inactive value |
| ⌃⌥⌘= | Enable or disable always on top |

V and N are the keys to the left and right of B. Version 1.1.0 and earlier used Control + Option
only, with ← and → for inactive windows. All of those are also default shortcuts of the window
manager Rectangle, so they changed.

## FAQ

**Why does macOS show the screen recording indicator?**
To see what is behind a window, the app captures the screen with Apple's ScreenCaptureKit. macOS shows its recording indicator in the menu bar while any window is transparent, and may ask now and then whether the app may keep recording. The capture is only used to draw the overlay, and the source code is here for you to check. If you stop the recording from that indicator, the app pauses and returns every window to normal; choose **Pause** in the menu again to continue.

**macOS says it cannot check the app for malware. What do I do?**
The app is free and not notarized by Apple (notarization needs a paid Apple Developer membership), so macOS cannot check it. Either open **System Settings › Privacy & Security**, scroll down and click **Open Anyway**, or, after copying the app to Applications, run `xattr -dr com.apple.quarantine /Applications/SpookyView.app` in Terminal and open the app again.

**Why do I need Open Anyway?**
The app is only ad-hoc signed, not signed or notarized by Apple, so Gatekeeper blocks the first launch. **Open Anyway** (step 3) is the normal macOS way to allow it. You can read and build the complete source yourself.

**Apple silicon or Intel?**
Both. The release is a universal app (arm64 and x86_64) for macOS 14 or later.

**I updated and the permissions stopped working.**
macOS ties both permissions to this exact build. After an update the app opens the welcome window when one is missing; use **Grant…** and **Repair…** there, or remove the old entries with **−** in System Settings › Privacy & Security and grant them again.

**The welcome window says Accessibility is "Not granted", but it is switched on in System Settings.**
The app is only ad-hoc signed, so macOS can keep a switched-on entry that belongs to an earlier install and no longer matches this build. The switch looks on, but macOS does not trust this copy. The app checks Accessibility with a real call, not only the system flag, so it shows **Not granted** when the permission does not actually work. Click **Repair…** in the welcome window. It removes only this app's Accessibility entry (it runs `tccutil reset Accessibility org.spookyviewformac.SpookyView`) and asks macOS again. Switch the new entry on, then quit and reopen the app. If Screen & System Audio Recording shows **Not granted** while it is on, quit and reopen the app first; if that does not help, remove the entry with **−**, add the app again, and reopen it. The **Grant Permissions…** menu item disappears once both checks pass.

**How do I uninstall?**
Choose Quit from the menu bar ghost, delete SpookyView from Applications, and remove its entries under Screen & System Audio Recording and Accessibility. Optionally delete its settings file, `~/Library/Preferences/org.spookyviewformac.SpookyView.plist`.

## How it works on a Mac

macOS does not let one app change the opacity of another app's window. (The only
known way is to inject code into the Dock, which needs System Integrity Protection
partly turned off.) This port fakes it instead:

- For each window that a rule makes transparent, the app captures what is **behind**
  the window with ScreenCaptureKit. It draws that capture in a click-through panel
  placed directly above the window, at strength `1 − opacity`. On screen you see
  `opacity × window + (1 − opacity) × background`, the same blend real transparency
  gives. Clicks, typing and scrolling still go to the real window.
- **Always on top:** while another app is active, a floating live copy of the window
  is shown above everything, blended at the window's opacity. Clicking the copy
  switches to the real window.
- While a window is dragged or resized, the effect is dropped and comes back on
  mouse-up.

Trade-offs: macOS shows its screen-recording indicator in
the menu bar while any window is transparent, macOS may ask now and then whether the
app may keep recording the screen, and there is a short delay when windows change
order (up to 0.1 s).

## What is the same as Windows, and what changed

| Windows | Mac |
|---|---|
| Notification-area icon, single click or right click opens the menu | Menu bar ghost; click opens the menu (Open…, Settings…, Introduction…, About, Pause, Quit) |
| Double-click the icon or start the app again opens Setup | Choose **Open…**, or open the app again (Finder, Spotlight): Setup opens |
| Rules per exe, per window class, and "[All other apps]" | Rules per app (bundle identifier), per window, and "[All other apps]". A window rule matches the window **type** (Accessibility subrole, such as `AXStandardWindow` or `AXDialog`) or a **title** substring. Title rules are checked first, then type rules, then the app rule, then the global rule |
| Opacity for the active window, optional separate value for inactive windows, 10–100 % (0 % with "Allow full transparency") | Same |
| Always on top (per app or window, never global) | Same rule; shown as a floating live copy (see above) |
| Pause; "Restore windows on pause" | Same. Without "restore", existing overlays keep following their windows but are frozen; a floating copy still makes way when you switch to its window |
| Start at login (Run key) | SMAppService (System Settings › General › Login Items) |
| Update check against the author's server | Checks this project's public GitHub releases and can install the update in one click (see Updates) |
| Registry | UserDefaults (`~/Library/Preferences/<bundle id>.plist`, one JSON document) |

Hotkeys are off by default (Settings › Enable hotkeys). They act on the active
window's rule: its window rule, else its app rule. If the app has no rule, one is
created at 50 %. MacBooks have no Insert, Home, End or Page keys, so the keys moved;
all use **Control + Option + Command**, which does not clash with the defaults of Rectangle:

| Upstream | Mac | Action |
|---|---|---|
| Ctrl+Shift+Insert | ⌃⌥⌘T | Enable or disable transparency |
| Ctrl+Shift+Page Up | ⌃⌥⌘↑ | Increase transparency (active window) |
| Ctrl+Shift+Page Down | ⌃⌥⌘↓ | Reduce transparency (active window) |
| Ctrl+Shift+Delete | ⌃⌥⌘B | Enable or disable the separate inactive value |
| Ctrl+Shift+Home | ⌃⌥⌘V | Increase transparency (inactive windows) |
| Ctrl+Shift+End | ⌃⌥⌘N | Reduce transparency (inactive windows) |
| Ctrl+Shift+= | ⌃⌥⌘= | Enable or disable always on top |

## Permissions

The app cannot grant permissions itself; the welcome window (ghost › Introduction…)
shows both with a **Grant…** button and updates every second. Screen & System Audio
Recording is needed for any transparency or always on top. Accessibility lets the
hotkeys find the active window and lets window-type rules read window subroles.

Because the app is only ad-hoc signed, macOS ties both permissions to this exact
build. After installing a new version you may have to remove the old entries (with
**−**) and grant them again.

## Manual test checklist

Do these on the target Mac after installing and granting both permissions:

1. Launch: the ghost appears in the menu bar and the Welcome window opens. Both
   permissions show **Granted**. No recording indicator yet (no rules are on).
2. Menu › **Open…**: select **[All other apps]**, tick **Enable transparency**, set
   **Active window** to about 60 %, click **Apply**. Every window now shows what is
   behind it, and the screen-recording indicator appears.
3. Click and type in a transparent window: input reaches the window, not the overlay.
4. Drag a transparent window by its title bar: it turns opaque while dragging and
   becomes transparent again on release, lined up with the window.
5. Switch between apps with ⌘Tab and clicks: the overlay stays on its window. Expect at most a brief flash.
6. Tick **Separate value for inactive window** and set **Inactive windows** to about
   30 %: the active window uses 60 % and all others 30 %.
7. **Add…** under Apps: pick a running app, **Add**. Its own rule now wins over
   [All other apps]. Untick **Enable transparency** for it: that app becomes opaque
   while others stay transparent.
8. Select that app, **Add…** under Windows: pick a window (type `AXStandardWindow`)
   or switch to **Title contains**, **Add**, and give it a different opacity.
9. Tick **Always on top** for an app, **Apply**, then click another app's window
   over it: a floating copy stays on top, and clicking it brings the real window forward.
10. Settings › **Enable hotkeys**, **OK**; in another app press ⌃⌥⌘T, ⌃⌥⌘↑ and ⌃⌥⌘↓
    and watch the opacity change; with Setup open, the change shows there too.
11. Menu › **Pause**: the ghost dims, and windows keep their current look but stop
    following focus changes (a floating copy still makes way for its own window). With
    **Restore windows on pause** on, pausing makes every window opaque.
12. Settings › **Start program when this user logs in**, then check System Settings ›
    General › Login Items.
13. Quit: all windows return to normal and the recording indicator goes away.
14. Set macOS to Dutch (or run with `-AppleLanguages '(nl)'`): menus and windows are Dutch.
15. Optional: report the CPU use shown in Activity Monitor with three transparent windows.

## Build

Needs only the Command Line Tools (Swift 6) on macOS 14 or later; Xcode is not needed.

```sh
scripts/build.sh          # tests, universal app, icons, ad-hoc signature, DMG
scripts/test.sh           # unit tests only
ARCHS=arm64 SKIP_TESTS=1 scripts/build.sh   # quicker local build; fails if a named architecture does
```

Output: `build/SpookyView.app` and `build/SpookyView-<version>.dmg`. The app name and
version are set in one place, `AppInfo` in `Sources/SpookyCore/AppInfo.swift`.
`BUNDLE_ID=...` overrides the bundle identifier (default
`org.spookyviewformac.SpookyView`).

`build/SpookyView.app/Contents/MacOS/SpookyView --self-test <dir>` builds the menu and
every window, prints their state and renders each window to `<dir>/*.png`. It does
this without needing Screen Recording, never saves settings, and quits.

## What has been verified, and what has not

Verified on a build Mac (Apple silicon, macOS 26.7.3 and 27.2):

- The unit and property tests pass. They cover rule matching (including the
  compiled fast path against a reference matcher), opacity and slider math, the hotkey
  steps, settings persistence (including old or corrupt data), the update logic (version
  comparison, release parsing, the request, the daily schedule, checksums and a complete
  install from a real disk image, with the download answered by the test), the overlay
  engine with pretend displays (following, dragging, pausing, always on top, and capture
  that fails, is locked out or is stopped by the user), the app's own windows and overlay
  panels (built, but not shown), and that every English and Dutch string exists.
- `scripts/build.sh` produces a universal (arm64 + x86_64) app and a DMG. `codesign --verify --strict` passes.
- The app launches and adds one menu bar item. On macOS 26 the item is hosted by
  Control Center: its window appears when the app starts and disappears when it quits.
  The Welcome window opens on first launch.
- The `--self-test` run shows the menu, the Setup, Settings, Welcome, Add app and Add
  window windows, and the About credits, in English and Dutch.

**The changes to the overlay code since version 1.1.0 have not been checked on a real
screen.** They are only covered by the tests above, with pretend displays and captures.
These were measured on a real screen with the code of version 1.1.0 (macOS 27.2, one
display), and not repeated since:

- A window at 50 % shows the right blend of itself and what is behind it, the overlay
  follows the window when it moves, disappears during a drag and is back in line after it,
  and a click reaches the window below it. Overlays of other apps keep following while one
  app hangs. The hotkey for transparency (⌃⌥T then) turns the effect on and off.
- The colours in the floating "always on top" copy were slightly off on a display with a
  wide colour range: pure red showed as (234, 51, 35). This is a known fault.

Not verified:

- Behaviour with Spaces, full-screen apps, Mission Control, more than one display and the
  lock screen, and CPU use with several transparent windows. What is captured on several
  displays, and starting again after unlocking, is tested with pretend displays only.
- The new default hotkeys (⌃⌥⌘) on real windows and next to Rectangle, the launch-at-login
  toggle, and a real update of the installed app from GitHub, including its relaunch
  (see [docs/update-test-plan.md](docs/update-test-plan.md)).

Run the manual checklist above to check these.

## Project layout

```
Sources/SpookyCore/    rules (with compiled lookup), opacity math, hotkey actions, settings store, update check and install logic, en/nl text (tested)
Sources/SpookyView/    AppKit app: menu bar, windows, overlay engine, capture, hotkeys, self-update
Tests/SpookyCoreTests/ unit and property tests (swift-testing)
Tests/SpookyViewTests/ tests of the app's windows and overlay panels
Benchmarks/            SpookyBench, a rule-matching benchmark executable
Assets/                original Spooky View icon (.ico) and logo (.svg)
scripts/               build.sh, test.sh, make-icons.swift, update-cask.sh
packaging/homebrew/    Homebrew cask (for the tap) and its notes
.github/workflows/     CI (tests) and release (DMG, GitHub release, cask update)
```

## License

Spooky View: Copyright (c) 2022 Martijn van Antwerpen. macOS port: Copyright (c) 2026
Spooky View for Mac contributors. Licensed under the GNU General Public License v3.0
or later, with NO WARRANTY. See [LICENSE](LICENSE) and [NOTICE](NOTICE). Anyone who
distributes the app must also offer the complete source, as the DMG does.
