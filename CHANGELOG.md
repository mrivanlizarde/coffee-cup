# CHANGELOG

Newest first. One entry per working session. The *why* is the point.

## 2026-12-04 — v1.1.1: Decaf can no longer trap you in the dark

**Why.** Ivan came back to a running Decaf and pressed the space bar instead of Caps
Lock. Nothing happened. He turned the brightness up and Decaf kept dimming it. Tapping
Caps Lock did not reliably bring it back, and the Caps Lock presses had flipped Caps Lock,
so his password failed at the lock screen until he worked his way out by hand. His friend
Gabriel had described the same error. Reproduced here on the first try: after a space-bar
press, a Caps Lock key event no longer ended Decaf, and in one run another app had taken
the keyboard so no key reached Decaf at all.

**Cause.** Three design choices that each looked safe on their own. v1.1.0 (1) ended only
on Caps Lock or Escape, (2) heard them only while its own black window had the keyboard,
and (3) re-darkened the screen every 2 s in case auto-brightness lifted it. Macs also
ignore a quick Caps Lock tap by design, and on macOS 14+ an app cannot reliably take focus
back, so "take focus back if lost" did not work.

**Fix.** Any key, anywhere, ends Decaf, watched system-wide through
`CGEventSource.secondsSinceLastEventType` (no permission, independent of focus, sees Caps
Lock as a modifier change). Turning the screen brightness up also ends it, and nothing
re-darkens. The black window still swallows the waking key so it does not land in another
app, but ignores `flagsChanged`, because AppKit sends a synthetic one when focus moves and
a dialog would otherwise wake the screen. On the way out Caps Lock is restored (and again
0.4 s later), and the app you were in gets the keyboard back.

**Verified live,** on the Developer ID build in /Applications, each from a fresh Decaf and
measured with DisplayServices and KeyboardBrightnessClient (on: 1.000/1.000, Decaf:
0.000/0.000): untouched for 6 s stays dark; space bar, Caps Lock, Escape, a letter, each
wake it with levels restored, Caps Lock off and the previous app in front; Finder taking
focus does not wake it, and a key afterwards does; raising the brightness to 0.4 by hand
wakes it and it stays up. Toggle on and off, and `kill -9` leaves no orphan.

**Released as v1.1.1** the same day: Apple Accepted (app zip and DMG), both stapled; the app
inside the mounted DMG validates, `spctl` says Notarized Developer ID, reads 1.1.1, universal,
byte-identical to the tested build. DMG sha256 `5c28aadf…99707a`.

## 2026-11-09 (later) — v1.1.0 released: Decaf

**Why.** Ivan wanted Decaf in friends' hands. He asked about the Mac App Store as a way
to get them updates; it does not fit (Decaf's private frameworks are rejected under
guideline 2.5.1, the sandbox forbids spawning `caffeinate`, and DMG installs would not
move over anyway). Sparkle in-app updates were weighed and deferred: about two people
have the app, so a text per release beats a new dependency. v1.0.0 does not update
itself, so Jacob needs the new link.

**What.** `VERSION` 1.1.0, README download link, cask version and sha. `make release`
ran clean on the first try with the `--show-bin-path` Makefile fix.

**Verified.** Apple: Accepted (app zip and DMG), both stapled. In the mounted DMG the app
validates its own ticket, `spctl` says "accepted, source=Notarized Developer ID", it reads
1.1.0, is universal, and is byte-identical to the build. DMG sha256 `c4f1150f…e15951`.

## 2026-11-09 — Caps Lock leaves Decaf

**Why.** Ivan: the Caps Lock light is what is calling for your attention, so Caps Lock
should be the key that answers it. Escape was an arbitrary choice; the blinking key is
the obvious one.

**What.** The black Decaf window now leaves on Caps Lock (a `flagsChanged` event, key
code 57). That press flips Caps Lock itself, so on the way out Decaf puts Caps Lock back
to the state it had on the way in, then sets the light to match; otherwise the next thing
typed would come out in capitals. Escape still works as a backup for anyone who has not
been told. The menu tooltip, README and START_HERE say Caps Lock.

**Verified live.** Scripted: Decaf in (screen 0.000, keyboard 0.000), a Caps Lock key
event out (1.000, 0.148 restored, cup still on, Caps Lock off); same with Escape. Then
Ivan with a real Caps Lock press: the screen came back and Caps Lock was left off.

## 2026-11-08 — Decaf: awake, but dark

**Why.** For long jobs Ivan was dimming the screen by hand until it went off, and the
keyboard backlight stayed lit anyway. He wanted one menu item that does it all, a light
that says the Mac is still working, and Escape to come back. This grows the app past its
"one action, two menu items" rule; the cost (private Apple frameworks that a macOS update
could break) was put to him before building and he chose to build it.

**What.** Right-click → **Decaf** (top of the menu). It turns Coffee Cup on, saves the
built-in screen and keyboard brightness, sets both to zero, covers every screen with a
black window above the menu bar, and blinks the Caps Lock light 1-2-3, pause, 1-2-3. The
Escape key itself cannot light alone (the backlight is one zone); Caps Lock is the only key
with its own light, so that is the blinker, by Ivan's choice. Escape restores the levels it
found (his choice over "all the way up") and leaves Coffee Cup on. The black window is
what catches Escape, so no Accessibility permission is needed. New file `Decaf.swift`.

**Also.** `make app` failed in a fresh worktree: the 2026 SwiftPM writes the universal
binary to `.build/out/`, not `.build/apple/`. The Makefile now asks `swift build
--show-bin-path`. The installed app on Ivan's Mac had been signed "Apple Development"; it
is now Developer ID, matching the release, because the Caps Lock light may need an Input
Monitoring grant and grants bind to the signature. START_HERE's install line says so.
PLAN's release checklist, unticked since v1.0.0 shipped, is ticked.

**Verified live, 2026-11-08, on the Developer ID build in /Applications.** Left-click on
and off with `caffeinate -dims -w <pid>` and the `pmset` assertion; right-click shows Decaf,
Launch at Login (still ticked after the re-sign), Quit, and does not toggle; in Decaf the
screen read 0.000 and the keyboard 0.000 (from 1.000 and 0.148), the screen capture was
solid black, caffeinate was running; after Escape both read 1.000 and 0.148 and the cup was
still on; left-click toggled after Decaf; `kill -9` left no orphan. The Caps Lock blink was
confirmed by Ivan's eyes (the one thing a script cannot see); no Input Monitoring prompt
was needed on his Mac.

## 2026-11-03 (later) — First real release: v1.0.0, signed, notarized, downloadable

**Why.** Jacob Patrick asked for the no-sleep trick for footage transfers, and Ivan wanted
him to install Coffee Cup like any normal app. That needs Apple's notarization, which this
project had skipped on 2026-10-15 because nobody had asked for a download.

**What happened.** Xcode refused to create the Developer ID certificate ("only the Account
Holder", to the Account Holder). Ivan made it on the web from a CSR Sonny generated; the key
and certificate were imported into the login keychain and the key file deleted. The
app-specific password path to notarytool failed twice with 401 on a correct password; an App
Store Connect API key validated first time, so START_HERE now prescribes the key. The first
DMG passed notarization but the app inside it had no stapled ticket, so `make release` gained
a `notarize-app` stage (zip, notarize, staple the .app) before the DMG is built; the DMG was
re-cut and re-notarized and the release asset replaced within minutes of the first upload.

**Verified.** Apple: Accepted, twice (app zip and DMG). Stapler validates both the DMG and the
app inside the mounted image. `spctl` on the mounted app: "accepted, source=Notarized Developer
ID". The GitHub asset downloaded back and matched the sha256 of the file Apple accepted:
`06e0430c…93bbd`. README now leads with the download; the cask carries the sha.

**Not done.** The Homebrew tap repo (`mrivanlizarde/homebrew-tap`) does not exist, so
`brew install` is still not a thing; the cask file is ready for it.

## 2026-11-03 — Release prerequisites checked; team id corrected

**Why.** Jacob Patrick asked Ivan for "that code thing you use so the computer doesn't sleep
while it's transferring footage." Ivan wants to send him Coffee Cup as a normal download, no
Xcode on Jacob's side. That is exactly the notarized DMG `make release` was built to produce.

**What.** Rebuilt `make app` on Xcode 27.2 / macOS 27.2: compiles, universal (arm64 + x86_64),
ad-hoc signature valid. Confirmed what is missing: a Developer ID Application certificate
(only an Apple Development one is in the keychain) and the `coffee-cup-notary` keychain
profile. Confirmed the account can issue one: Xcode lists team `LD587PB2H8` "Ivan Lizarde"
as a paid Individual membership. `START_HERE.md` had the team as `K55TBYNKUC` (the user id
printed in the certificate name) and the Apple ID as the work address; both corrected so the
notarytool line works first time.

**Not done.** The two one-time steps still need Ivan's Apple ID and his hands. No release yet.

## 2026-10-15: honest install, and a tip jar

The README promised a notarized DMG, a GitHub release and a Homebrew tap. None of them
existed, so anyone who found the repo hit a dead link on step one. Ivan chose honesty
over notarizing: the install section now says to build from source, through a new
`make install` that ad-hoc signs and copies the app into /Applications. It has to live
there because Launch at Login records the app's path, which is the bug the M5 move
exposed. The release pipeline stays in the Makefile for the day it is notarized.

Added a tip jar (buymeacoffee.com/mrivanlizarde) to the README and `.github/FUNDING.yml`.
Coffee Cup stays free under MIT. Free alternatives already cover this ground
(Amphetamine, KeepingYouAwake), so a price was never realistic; a tip is.

## 2026-09-08 — published to GitHub

Repo created public at https://github.com/mrivanlizarde/coffee-cup and pushed.

Ivan raised a concern that an app this simple would fail Apple's review. It would
not, because it never meets a reviewer: the Mac App Store's "Minimum Functionality"
rule (guideline 4.2) applies only to App Store submissions, and Coffee Cup ships as
a notarized DMG outside the store. Notarization is an automated malware scan with no
human judgment about whether an app is substantial enough to exist.

Recorded here because the question will come back if the project is ever revisited:
if Coffee Cup ever *did* target the App Store, the blocker would not be simplicity.
Amphetamine does this same job and has been on the store for years. The blocker would
be the sandbox, which forbids spawning `/usr/bin/caffeinate` at all. It would require
rewriting to call `IOPMAssertionCreateWithName` directly. Not worth doing for an app
handed to friends.

## 2026-09-08 — v1.0.0, first build

Ivan asked for a menu bar toggle for `caffeinate -dims`, shareable with friends
and public on GitHub. Before coding, four blind spots were raised and settled:

- **Distribution.** Only an Apple Development certificate existed on the Mac.
  Ivan confirmed he is in the paid Developer Program, so the pipeline targets a
  Developer ID signed, notarized DMG rather than a "right-click to open" README
  workaround. The certificate and notary credentials still need creating by
  hand (see START_HERE).
- **Quitting.** A single-click toggle leaves no room for a menu, so right-click
  opens a two-item menu (Launch at Login, Quit). Nothing else, by decision.
- **Icon.** System SF Symbols rather than a custom drawing, because template
  rendering handles light and dark menu bars for free.
- **Name.** Coffee Cup.

Built with SwiftPM plus a Makefile instead of an Xcode project so the entire
build is one readable file. `caffeinate` is launched with `-w <app pid>` so a
crash or force-quit can never leave a ghost process keeping the Mac awake.
Verified live: toggle on, toggle off, right-click menu, force-kill orphan test,
and `pmset -g assertions` showing the assertion on behalf of the app.

Found while testing: a manual `caffeinate -dims` from Ivan's own Terminal had
been running since 10:00 that morning. That is the problem this app replaces.
