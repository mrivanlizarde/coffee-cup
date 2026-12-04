# PLAN

## Shipped (v1.0.0, 2026-09-08)

- [x] Status item with two states: grey cup (off), white cup with steam (on)
- [x] Left-click toggles `caffeinate -dims`, tethered to the app's pid
- [x] Right-click menu: Launch at Login, Quit
- [x] Universal binary, macOS 14+
- [x] App icon generated from the same SF Symbol
- [x] Makefile pipeline: build, sign, DMG, notarize, staple, Gatekeeper check
- [x] Docs: START_HERE, README, PLAN, CHANGELOG, LICENSE (MIT)
- [x] Homebrew cask template in `Casks/`

## Released (v1.0.0, 2026-11-03)

- [x] Create the Developer ID Application certificate (web CSR; Xcode refused)
- [x] Store notary credentials as the `coffee-cup-notary` keychain profile (API key)
- [x] `make release` and confirm `spctl` accepts the DMG
- [x] Create the public GitHub repo `mrivanlizarde/coffee-cup` and push (2026-09-08)
- [x] Create a GitHub release for v1.0.0 with the DMG attached

## Decaf (released in v1.1.0, 2026-11-09)

- [x] Right-click → Decaf: Mac awake, screen and keyboard dark, Caps Lock blinks 1-2-3
- [x] Any key, or brightness turned up, restores the levels it found; Coffee Cup stays on
      (v1.1.1, 2026-12-04; v1.1.0 accepted only Caps Lock or Escape and could trap you)
- [x] Release as v1.1.0 (`VERSION` in the Makefile, `make release`, `gh release create`,
      README download link, cask version and sha)
- [ ] Text Jacob the new link; v1.0.0 does not update itself. Sparkle (in-app updates)
      was weighed 2026-11-09 and deferred: about two people have the app, so a text per
      release is cheaper than a dependency. Revisit if that list grows.

## Still open
- [ ] Create `mrivanlizarde/homebrew-tap`, copy `Casks/coffee-cup.rb` in with
      the real sha256 (printed at the end of `make notarize`)
- [ ] Have one friend on an Intel Mac and one on macOS 14 install it cold

## Deliberately not planned

Timers, schedules, battery-aware behaviour, keyboard shortcuts, preferences
window, Sparkle auto-updates. Each one is a reason the app would stop being
"one click, nothing to configure". Revisit only if Ivan changes the goal.

## Open questions

- Should the release be automated with a GitHub Actions workflow? It would
  need the Developer ID certificate and notary password stored as repository
  secrets. For a one-person project that ships rarely, `make release` on the
  Mac is simpler and keeps the signing key off GitHub. Decision deferred until
  the second release.
