# Screenshots

`docs/images/app-setup-*.png`, `app-welcome-*.png` and `app-settings-*.png` are the app's real windows,
rendered by `SpookyView --self-test <dir>` with default settings. That mode needs no Screen Recording
permission, so these were captured honestly without faking anything. Each window exists twice,
`-light.png` and `-dark.png`, and the README switches between them with
`<picture>` and `prefers-color-scheme`, so GitHub shows the one that matches the reader's theme.

## How they were made

- **Default settings.** `--self-test` reads the saved settings of the bundle identifier it runs as, so
  a copy that has been used shows its own rules. Build with a throwaway identifier
  (`BUNDLE_ID=org.example.SpookyViewShots scripts/build.sh`) so the windows show the first-run state.
- **Permissions.** Run the built `.app` through LaunchServices (`open -n -W --stdout out.log
  build/SpookyView.app --args --self-test <dir>`), not the bare binary from a terminal. The terminal's own
  permissions would otherwise be reported as granted. Both permissions then show **Not granted**, the
  state of a fresh install.
- **Light.** The built-in self-test renders with the Aqua (light) appearance, so `-light.png` is its
  unmodified output.
- **Dark.** The self-test is fixed to the light appearance, so the dark images come from a scratch copy
  of the sources where only the render step differs: `NSApp.appearance` is `.darkAqua` and the content view
  is painted with the dark window background before it is drawn. The windows, text and controls are
  the app's own; nothing is drawn by hand. The app source in this repository is not changed.
- **Settings, since the hotkeys changed.** `app-settings-*.png` were rendered from the same window in a
  scratch copy of the tests, without showing it, at double size and then scaled down.

## Still missing (need a Mac with Screen Recording granted)

These cannot be captured without the permission, and must not be drawn by hand. Add them here and
reference them from the README's Screenshots section, each as a light and a dark `<picture>` pair
(capture once in each macOS appearance):

| File | What to capture |
|---|---|
| `docs/images/menubar-ghost-{light,dark}.png` | The menu bar with the ghost icon and its open menu (Open…, Settings…, Pause, Quit). Crop to the menu bar; no other status items or personal names. |
| `docs/images/setup-with-rules-{light,dark}.png` | The Setup window with [All other apps] ticked and an app rule, the sliders at about 60 %. |
| `docs/images/before-after-{light,dark}.png` | The same window opaque (left) and see-through at about 60 % (right) over a neutral wallpaper or plain document. Use non-personal content. |
| `docs/images/demo.gif` (optional) | A short loop: moving the opacity slider on a real window. Keep it under about 1.5 MB. It cannot follow the reader's theme, so pick a neutral wallpaper that reads on both. |

Keep each image small (PNG under ~300 KB), give it alt text in the README, and avoid personal data,
file paths and private names. Images with transparent areas look wrong on one of the two themes, so
export them with an opaque background.
