cask "topswitch" do
  version "1.1.4"
  sha256 "6bab451bd471293e8c9f0a6d91d5caaecf42283a6ec7840f9d40547744337387"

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
