# Manual test plan: one-click update

The unit tests cover the logic (versions, release parsing, schedule, checksums) and install
a made-up app from a real disk image in a temporary folder. The parts below need the real
app, its permissions and a real relaunch, so run them by hand before releasing a build that
changes the updater.

Setup: build two versions, for example the current one and a copy with `AppInfo.version`
raised (`ARCHS=arm64 SKIP_TESTS=1 scripts/build.sh` for each). To test without publishing,
temporarily point `AppInfo.latestReleaseAPIURL` and the asset links at a local server that
serves a fake `releases/latest` JSON and the two files (the asset URLs must stay on
`github.com/thewyattbrocato/spooky-view-mac/releases/download/`, so for a local run also
relax `ReleaseParser.trustedAssetURL`; never ship that change). The easiest full test is
publishing a pre-release-free test release after merge and updating from the previous build.

Copy the older app to `/Applications` and start it for every case unless noted.

| # | Do | Expect |
|---|---|---|
| 1 | Start the old app with a newer release published | Within seconds: **Update to X…** at the top of the menu, followed by a separator, and one alert "Version X is available" with **Update Now** and **Later** |
| 2 | Choose **Later**, quit, start again | The menu item is still there; no alert this time |
| 3 | Settings › tick **Do not check for updates automatically**, OK, quit, `defaults delete org.spookyviewformac.SpookyView SpookyViewUpdateState`, start again | No request is made (watch with Little Snitch or `nettop`); no menu item. **Check for Updates…** still works |
| 4 | Menu › **Check for Updates…** on the newest version | "You're up to date" with the version |
| 5 | **Check for Updates…** with Wi-Fi off | One error message; the background check at launch (Wi-Fi off) shows nothing |
| 6 | **Update Now** | Menu item reads "Updating…" and is disabled. The app quits and reopens as the new version (About shows it). `/Applications` contains only `SpookyView.app` (no `.SpookyView-update.app`, no `.SpookyView-previous.app` after the new version has started). `hdiutil info` lists no leftover image; `$TMPDIR` has no `SpookyViewUpdate-*` folder |
| 7 | Same, with Screen Recording and Accessibility previously granted | If macOS kept the trust, no window opens. If a permission was dropped, the welcome window opens with the missing permission, **Grant…** and (for Accessibility) **Repair…** |
| 8 | Same with **Do not show again** ticked in the welcome window and a permission dropped by the update | The welcome window still opens once after the update |
| 9 | Serve a `.sha256` file with a wrong hash | Error "did not match its published checksum"; the installed app is unchanged; no DMG left behind |
| 10 | Make the folder read-only (`chmod a-w` on the folder holding the app, or run the app from a mounted DMG) and click **Update Now** | Alert "could not be installed automatically" with **Open Release Page** and **Show Download**; the app is unchanged; **Show Download** reveals the DMG in Finder |
| 11 | Kill the app during the download (Activity Monitor) | The installed app is unchanged and starts normally |
| 12 | Make the swap fail by serving a DMG whose app has another bundle identifier | Alert (not installed); the installed app is unchanged |
| 13 | Install with Homebrew (`brew install --cask` from a local copy of the cask), then **Update Now** | The alert mentions `brew upgrade --cask spooky-view`; the self-update works; `brew list --cask spooky-view` still lists the cask |
| 14 | Start two copies while updating | The old one quits first; the new one opens (single-instance hand-off is not triggered) |
| 15 | Set macOS to Dutch | Menu item, alerts and the settings checkbox are Dutch |

Rollback check: after step 6 but before starting the new version for the first time (for
example by quitting it right away with the helper still pending), `.SpookyView-previous.app`
in `/Applications` is the previous version and can be renamed to `SpookyView.app` to go back.
