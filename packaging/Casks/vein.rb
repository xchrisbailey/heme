cask "vein" do
  version "0.1.0"
  sha256 :no_check # Replace with SHA-256 from scripts/package-release.sh

  url "https://github.com/xchrisbailey/vein/releases/download/v#{version}/Vein-#{version}-arm64.dmg"
  name "Vein"
  desc "Dead-fast, native-feeling macOS application launcher written in Blood"
  homepage "https://github.com/xchrisbailey/vein"

  depends_on macos: ">= :sequoia"
  depends_on arch: :arm64

  app "Vein.app"

  zap trash: [
    "~/.config/vein",
    "~/Library/Application Support/vein",
  ]
end
