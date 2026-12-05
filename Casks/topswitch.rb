cask "topswitch" do
  version "1.0.1"
  sha256 "ac8e5d54da3e8392bf77f4d48ecae261a7cbbac34d2fce04abaa478877aee324"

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
    TopSwitch is ad-hoc signed (open-source without an Apple Developer ID).
    If macOS Gatekeeper reports that TopSwitch is damaged or cannot be verified, run:
      xattr -cr /Applications/TopSwitch.app

    TopSwitch also requires Accessibility permission to listen to top menu bar scroll events.
    On first launch, click "打开系统设置" and enable TopSwitch (or drag its icon into the list).
  EOS
end
