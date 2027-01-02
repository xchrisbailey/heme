cask "heme" do
  version "0.3.10"
  sha256 :no_check # Replace with SHA-256 from scripts/package-release.sh

  url "https://github.com/xchrisbailey/heme/releases/download/v#{version}/Heme-#{version}-arm64.dmg"
  name "Heme"
  desc "Dead-fast, native-feeling macOS application launcher written in Blood"
  homepage "https://github.com/xchrisbailey/heme"

  depends_on macos: ">= :sequoia"
  depends_on arch: :arm64

  auto_updates true

  app "Heme.app"

  zap trash: [
    "~/.config/heme",
    "~/Library/Application Support/heme",
  ]
end
