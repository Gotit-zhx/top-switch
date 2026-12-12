cask "topswitch" do
  version "1.2.1"
  sha256 "0a6682703b61aa4ae5d2978f2a29549f5cf9a059b5f11728b2bd1af3fba8205a"

  url "https://github.com/Gotit-zhx/top-switch/releases/download/v#{version}/TopSwitch-#{version}.dmg"
  name "TopSwitch"
  desc "Switch macOS Spaces and drive native Command+Tab from the menu bar"
  homepage "https://github.com/Gotit-zhx/top-switch"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :ventura

  app "TopSwitch.app"

  uninstall quit: "com.topswitch.app"

  zap trash: [
    "~/Library/Preferences/com.topswitch.app.plist",
  ]

  caveats <<~EOS
    TopSwitch uses a persistent project signing certificate. It is not notarized by Apple.
    If macOS Gatekeeper reports that TopSwitch is damaged or cannot be verified, run:
      xattr -cr /Applications/TopSwitch.app

    TopSwitch also requires Accessibility permission to listen to top menu bar scroll events.
    On first launch, click "打开系统设置" and enable TopSwitch (or drag its icon into the list).
  EOS
end
