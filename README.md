# Spooky View for Mac

Spooky View for Mac makes the windows of other apps see-through. Pick an app (or
all apps), choose how transparent its windows should be, and keep working: you can
still click and type in them as usual. It lives in the menu bar as a small ghost.

It is a Mac port of [Spooky View](https://github.com/littletijn/spooky-view) for
Windows, made by **Martijn van Antwerpen**. All credit for the idea, the design, the
ghost icon and the original program goes to him. This port is unofficial and is not
made or supported by him.

- **Free and open source**, under the GNU General Public License v3.0 or later
  ([LICENSE](LICENSE), [NOTICE](NOTICE)).
- **Not signed by Apple**, so the first launch needs **Open Anyway** (step 3 below).
- **No warranty** of any kind.

## Download

**[Download SpookyView-1.0.0.dmg](https://github.com/thewyattbrocato/spooky-view-mac/releases/latest)**
from the latest release.

Requirements: macOS 14 Sonoma or later, on Apple silicon or Intel.

## Install

1. Open `SpookyView-1.0.0.dmg` and drag **SpookyView** to **Applications**.
2. Open SpookyView from Applications. macOS refuses because the app is not signed
   by Apple; click **Done**.
3. Open **System Settings › Privacy & Security**, scroll down to the message about
   "SpookyView", click **Open Anyway** and confirm with your password.
4. Grant the two permissions the welcome window asks for (its **Grant…** buttons
   open the right place in System Settings › Privacy & Security):
   - **Screen & System Audio Recording**: required. Turn on **Spooky View for Mac**
     (add it with **+** from Applications if it is not listed).
   - **Accessibility**: recommended. Needed for the hotkeys and for window-type rules.
5. **Quit and reopen** the app (menu bar ghost › Quit). macOS applies the screen
   recording permission only to a fresh launch.

Then click the ghost › **Open…**, select **[All other apps]** or add an app, tick
**Enable transparency** and move the slider.

The disk image also holds `LICENSE.txt`, `NOTICE.txt`, this README and the complete
source code (`Source/SpookyView-<version>-source.tar.gz`).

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
| Pause; "Restore windows on pause" | Same. Without "restore", existing overlays keep following their windows but are frozen |
| Start at login (Run key) | SMAppService (System Settings › General › Login Items) |
| Update check against the author's server | Same request format, but `AppInfo.updateCheckURL` is `nil`, so no request is made until a URL is set |
| Registry | UserDefaults (`~/Library/Preferences/<bundle id>.plist`, one JSON document) |

Hotkeys are off by default (Settings › Enable hotkeys). They act on the active
window's rule: its window rule, else its app rule. If the app has no rule, one is
created at 50 %. MacBooks have no Insert, Home, End or Page keys, so the keys moved;
all use **Control + Option**:

| Upstream | Mac | Action |
|---|---|---|
| Ctrl+Shift+Insert | ⌃⌥T | Enable or disable transparency |
| Ctrl+Shift+Page Up | ⌃⌥↑ | Increase transparency (active window) |
| Ctrl+Shift+Page Down | ⌃⌥↓ | Reduce transparency (active window) |
| Ctrl+Shift+Delete | ⌃⌥B | Enable or disable the separate inactive value |
| Ctrl+Shift+Home | ⌃⌥← | Increase transparency (inactive windows) |
| Ctrl+Shift+End | ⌃⌥→ | Reduce transparency (inactive windows) |
| Ctrl+Shift+= | ⌃⌥= | Enable or disable always on top |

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
10. Settings › **Enable hotkeys**, **OK**; in another app press ⌃⌥T, ⌃⌥↑ and ⌃⌥↓
    and watch the opacity change; with Setup open, the change shows there too.
11. Menu › **Pause**: the ghost dims, and windows keep their current look but stop
    following focus changes. With **Restore windows on pause** on, pausing makes
    every window opaque.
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
ARCHS=arm64 SKIP_TESTS=1 scripts/build.sh   # quicker local build
```

Output: `build/SpookyView.app` and `build/SpookyView-<version>.dmg`. The app name and
version are set in one place, `AppInfo` in `Sources/SpookyCore/AppInfo.swift`.
`BUNDLE_ID=...` overrides the bundle identifier (default
`org.spookyviewformac.SpookyView`).

`build/SpookyView.app/Contents/MacOS/SpookyView --self-test <dir>` builds the menu and
every window, prints their state and renders each window to `<dir>/*.png`. It does
this without needing Screen Recording, never saves settings, and quits.

## What has been verified, and what has not

Verified on the build Mac (macOS 26.7.3, Apple silicon, without Screen Recording permission):

- 36 unit tests pass. They cover rule matching, opacity and slider math, the hotkey
  steps, settings persistence (including old or corrupt data), the update-check
  request and decision, and that every English and Dutch string exists.
- `scripts/build.sh` produces a universal (arm64 + x86_64) app and a DMG. `codesign --verify --strict` passes.
- The app launches and adds one menu bar item. On macOS 26 the item is hosted by
  Control Center: its window appears when the app starts and disappears when it quits.
  The Welcome window opens on first launch.
- The `--self-test` run shows the menu, the Setup, Settings, Welcome, Add app and Add
  window windows, and the About credits, in English and Dutch.

Not verified, because Screen Recording cannot be granted from the build session:

- The overlay itself: how it looks, input pass-through, lining up during drags and
  focus changes, always on top, CPU use, and behaviour with Spaces, full-screen apps
  and Mission Control.
- The hotkeys acting on real windows, the launch-at-login toggle, and the update dialog
  (there is no server).

Run the manual checklist above to check these.

## Project layout

```
Sources/SpookyCore/    rules, opacity math, hotkey actions, settings store, update check, en/nl text (tested)
Sources/SpookyView/    AppKit app: menu bar, windows, overlay engine, capture, hotkeys
Tests/SpookyCoreTests/ unit tests (swift-testing)
Assets/                original Spooky View icon (.ico) and logo (.svg)
scripts/               build.sh, test.sh, make-icons.swift
```

## License

Spooky View: Copyright (c) 2022 Martijn van Antwerpen. macOS port: Copyright (c) 2026
Spooky View for Mac contributors. Licensed under the GNU General Public License v3.0
or later, with NO WARRANTY. See [LICENSE](LICENSE) and [NOTICE](NOTICE). Anyone who
distributes the app must also offer the complete source, as the DMG does.
