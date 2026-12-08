# Homebrew cask

`spooky-view.rb` installs `SpookyView.app` from the GitHub release DMG
(`SpookyView-<version>.dmg`), checked against its SHA-256. It requires macOS 14
(Sonoma) or later. Uninstalling quits and removes the app; `brew uninstall --zap`
also deletes its preferences file.

## Where it lives

This directory is the source of truth. It is meant to be published in a separate
tap repository, `thewyattbrocato/homebrew-tap`, at `Casks/spooky-view.rb`. Users
would then run:

```sh
brew install --cask thewyattbrocato/tap/spooky-view
```

The tap repository is not part of this repository and must be created separately.
Until it exists and contains the cask, that command does not work.

## Releasing

Pushing a `v*` tag runs `.github/workflows/release.yml`, which builds the DMG,
publishes the release with its SHA-256 and then runs
`scripts/update-cask.sh <version> <sha256>` to rewrite the `version` and `sha256`
lines here. It opens a pull request with that change (repositories must allow
"Allow GitHub Actions to create and approve pull requests" for that step; it is
non-fatal if not).

If the repository has a `TAP_TOKEN` secret (a token with write access to the tap),
the workflow also copies the cask into the tap's `Casks/` directory. Without the
secret, copy the file by hand after merging the cask pull request.

To update by hand: `scripts/update-cask.sh 1.0.1 "$(shasum -a 256 SpookyView-1.0.1.dmg | cut -d' ' -f1)"`.

## Gatekeeper and quarantine: why there is no `postflight`

The app is ad-hoc signed and not notarized by Apple. Homebrew downloads casks with
the quarantine attribute, so macOS treats a brew install like a manual download: the
first launch is blocked until the user chooses **Open Anyway** in System Settings.
The cask's `caveats` say so.

A `postflight` block running `xattr -dr com.apple.quarantine` would skip that prompt,
but the cask deliberately does not do this:

- Open Anyway is the user's informed decision to run software Apple has not
  checked. Removing quarantine silently makes that decision for them, which is
  convenient but not honest for unnotarized software.
- It would only hide the problem for brew users; the manual DMG install would still
  need Open Anyway, so the two paths would behave differently.
- Anyone who has read the caveats and accepts the risk can run
  `xattr -dr com.apple.quarantine /Applications/SpookyView.app` themselves.

Revisit this if the app is ever signed with a Developer ID and notarized: then
quarantine is no longer a problem and no workaround is needed.

## Checking the cask

```sh
brew style packaging/homebrew/spooky-view.rb
```

A full `brew audit --cask` needs the cask inside a tap (and the release to exist).
