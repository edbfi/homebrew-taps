# This cask is updated by the tap pipeline (pipelines/qbittorrent/).
# Do not edit the version or sha256 lines manually.
cask "qbittorrent" do
  version "5.3.2"
  sha256 "67d6b55c8da4ded29212f490c17f172c311d4d263974bcaea23ddacf06a8ced6"

  url "https://github.com/edbfi/homebrew-taps/releases/download/qbittorrent-latest/qBittorrent-#{version}.dmg"
  name "qBittorrent"
  desc "BitTorrent client"
  homepage "https://www.qbittorrent.org/"

  conflicts_with cask: [
    "c0re100-qbittorrent",
    "qbittorrent@lt20",
  ]
  depends_on macos: :ventura

  # Upstream's bundle name is lowercase; install it under the product's name.
  app "qbittorrent.app", target: "qBittorrent.app"

  postflight_steps do
    # Strip quarantine from the installed bundle so Gatekeeper lets the app launch.
    run "/usr/bin/xattr",
        args:         ["-r", "-d", "com.apple.quarantine", "{{appdir}}/qBittorrent.app"],
        must_succeed: false
  end

  zap trash: [
    "~/.config/qBittorrent",
    "~/Library/Application Support/qBittorrent",
    "~/Library/Caches/qBittorrent",
    "~/Library/Preferences/org.qbittorrent.qBittorrent.plist",
    "~/Library/Preferences/qBittorrent",
    "~/Library/Saved Application State/org.qbittorrent.qBittorrent.savedState",
  ]

  caveats <<~EOS
    Enjoying qBittorrent? Remember to support the project:
      https://www.qbittorrent.org/donate
  EOS
end
