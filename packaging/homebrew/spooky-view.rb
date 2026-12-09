cask "spooky-view" do
  version "1.1.0"
  sha256 "67470e1ffeef272a68f4f3cd2c4f208893ca11ea2b2c4efd84c5467a0534f361"

  url "https://github.com/thewyattbrocato/spooky-view-mac/releases/download/v#{version}/SpookyView-#{version}.dmg"
  name "Spooky View for Mac"
  desc "Menu bar app that makes other apps' windows see-through"
  homepage "https://github.com/thewyattbrocato/spooky-view-mac"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :sonoma"

  app "SpookyView.app"

  uninstall quit: "org.spookyviewformac.SpookyView"

  zap trash: "~/Library/Preferences/org.spookyviewformac.SpookyView.plist"

  caveats <<~EOS
    Spooky View for Mac is free and open source (GPL-3.0-or-later), an unofficial
    port of Spooky View by Martijn van Antwerpen.

    The app is only ad-hoc signed. It is NOT notarized by Apple, so macOS blocks the
    first launch. To allow it once:
      1. Open SpookyView from Applications and click Done on the warning.
      2. Open System Settings > Privacy & Security, scroll to the message about
         "SpookyView" and click Open Anyway, then confirm with your password.

    Then grant two permissions in System Settings > Privacy & Security:
      - Screen & System Audio Recording (required): turn on Spooky View for Mac.
      - Accessibility (recommended): needed for hotkeys and window-type rules.
    Quit and reopen the app afterwards; macOS applies screen recording to a new launch.

    The app can also update itself (menu bar ghost > Update to ...), and "brew upgrade --cask
    spooky-view" works too. Permissions are tied to the exact build, so after an update you
    may need to remove the old entries with "-" and grant them again.
  EOS
end
