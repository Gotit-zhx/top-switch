cask "topswitch" do
  version "1.2.5"
  sha256 "76ce9714bfdab22234300824b35905f93178ac1020f39beaab2e5590d2b2f43c"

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
    TopSwitch is self-signed and has not been notarized by Apple.
    If macOS cannot verify the developer, check the source and SHA-256 first.
    If macOS reports damage or malware, stop and check the download.
    See https://support.apple.com/en-us/102445 for Apple's guidance.

    TopSwitch uses Accessibility permission to recognize menu bar scrolling and switch Spaces or apps.
    Follow the setup window to open the correct pane in System Settings.
  EOS
end
