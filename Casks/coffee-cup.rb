# Homebrew cask for Coffee Cup.
# Lives in the tap repo mrivanlizarde/homebrew-tap as Casks/coffee-cup.rb.
# Update `version` and `sha256` for each release; `make notarize` prints the sha.
cask "coffee-cup" do
  version "1.1.0"
  sha256 "c4f1150f47496ce6a217faf40dfb4407772b92af2964f0048acdfd1ff5e15951"

  url "https://github.com/mrivanlizarde/coffee-cup/releases/download/v#{version}/CoffeeCup-#{version}.dmg"
  name "Coffee Cup"
  desc "One-click menu bar toggle for caffeinate -dims, with a dark Decaf mode"
  homepage "https://github.com/mrivanlizarde/coffee-cup"

  depends_on macos: ">= :sonoma"

  app "Coffee Cup.app"

  zap trash: [
    "~/Library/Preferences/com.ivanlizarde.CoffeeCup.plist",
  ]
end
