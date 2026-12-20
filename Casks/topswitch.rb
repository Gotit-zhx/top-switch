cask "topswitch" do
  version "1.3.3"
  sha256 "f320500e780c85249c1872d4fc286b5c8a9f1f6bfc2db44ad01a708b07c967bc"

  url "https://github.com/Gotit-zhx/top-switch/releases/download/v#{version}/TopSwitch-#{version}.dmg"
  name "TopSwitch"
  desc "Scroll on the macOS menu bar to switch Spaces and native Command+Tab apps"
  homepage "https://gotit-zhx.github.io/top-switch/"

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
