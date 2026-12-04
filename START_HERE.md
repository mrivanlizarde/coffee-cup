# START HERE

Read this first. Then read only the files the task touches.

## What this is

Coffee Cup is a macOS menu bar app whose job is to toggle `caffeinate -dims` on
and off with a click. Since 2026-11-08 it has one more thing, **Decaf**, at the top
of the right-click menu: the Mac stays awake with the screen and keyboard dark, the
Caps Lock light blinks 1-2-3 to show it is still on, and any key (that Caps Lock
included) or turning the brightness up brings everything back. Two Swift files, no dependencies, no sandbox, no App Store. It is shared with
friends as a signed, notarized DMG and published on GitHub under MIT.

The toggle is `Sources/CoffeeCup/CoffeeCupApp.swift`; Decaf is
`Sources/CoffeeCup/Decaf.swift`. The build is `Makefile`. Everything else is packaging.

## How to run it

```bash
cd ~/Code/coffee-cup
make dev
```

That builds a universal binary, wraps it in `build/Coffee Cup.app`, signs it
ad-hoc (valid on this Mac only), and opens it. A grey cup appears in the menu
bar.

## Installing it on a new Mac

`make dev` runs the app from `build/`, which is not an install. On 2026-09-29 the move to a
new Mac showed the cost: Coffee Cup had only ever lived in `build/`, so Migration Assistant
had nothing in Applications to carry, and the cup was simply gone. Install it properly,
signed with **Developer ID** (the same identity as the release; see the Decaf note under
"Load-bearing" for why it must not change between builds):

```bash
cd ~/Code/coffee-cup && osascript -e 'quit app "Coffee Cup"'; make sign && rm -rf "/Applications/Coffee Cup.app" && ditto "build/Coffee Cup.app" "/Applications/Coffee Cup.app" && open "/Applications/Coffee Cup.app"
```

Then right-click the cup and turn on **Launch at Login**. Launch at Login registers the
app's *path*, so it has to point at `/Applications` and not at `build/`, which the next
`make` deletes.

## How to verify it (reading the code is not verification)

1. **Look at the menu bar.** Grey cup and saucer, dimmed. Left-click it. It
   becomes a white cup with steam at full brightness.
2. **Confirm the process.** In Terminal:
   ```bash
   pgrep -fl "caffeinate -dims -w"
   ```
   You should see one line ending in the app's pid. Click again; it should
   print nothing.
3. **Confirm the assertion is real.** `pmset -g assertions | grep caffeinate`
   should show `PreventUserIdleSystemSleep` and `PreventUserIdleDisplaySleep`
   "on behalf of Process ID <app pid>" while on, and nothing while off.
4. **Right-click the cup.** A three-item menu: Decaf, Launch at Login, Quit.
   Right-click must *not* toggle the state. After the menu closes, a left-click must
   still toggle. (Both were bugs waiting to happen; see "Load-bearing" below.)
5. **Orphan test.** Turn it on, then `kill -9` the app. Within a second,
   `pgrep -fl caffeinate` must show nothing from Coffee Cup.
6. **Decaf.** Right-click → Decaf. The screen goes black (menu bar included), the
   keyboard backlight goes off, the Caps Lock light blinks 1-2-3, pause, and
   `pgrep -fl "caffeinate -dims -w"` shows Coffee Cup on. Leave it 6 s untouched: it
   must stay dark. Press Caps Lock once: screen and keyboard return to the levels they
   had before, the cup is still on, the app you were in has the keyboard again, and
   Caps Lock is in the state it was before Decaf (type a letter to check). Then the
   ways out that trapped Ivan on 2026-12-04, each from a fresh Decaf: the space bar;
   Escape; another app taking focus first (`osascript -e 'tell application "Finder" to
   activate'`, which must *not* wake it) and then a key; and raising the brightness
   by hand. Every one must bring it back. To measure
   rather than squint, read the levels with `DisplayServicesGetBrightness` and
   `KeyboardBrightnessClient brightnessForKeyboard:` before, during and after
   (a 20-line Swift script; 2026-11-08 read 1.000/0.148, 0.000/0.000, 1.000/0.148).

Steps 1–5 were run and passed on 2026-09-08 before the first commit, and again on
2026-11-08 and 2026-12-04 with Decaf in; step 6 in full on 2026-12-04.

## Release pipeline

```bash
cd ~/Code/coffee-cup
make release
```

Produces `dist/CoffeeCup-<version>.dmg`, signed with Developer ID, notarized,
stapled, and checked by Gatekeeper (`spctl`). Then create a GitHub release and
attach the DMG. Bump `VERSION` in the Makefile first.

### One-time setup before the first release

Both of these need Ivan's Apple ID and cannot be scripted.

1. **Developer ID Application certificate.** Xcode → Settings → Accounts →
   select the team **Ivan Lizarde (LD587PB2H8)** → Manage Certificates → **+** →
   Developer ID Application. **On 2026-11-03 Xcode refused with "This operation can
   only be performed by the Account Holder"** although ilizarde@mac.com is the Account
   Holder. The way round it: make a CSR with `openssl req -new -newkey rsa:2048 -nodes
   -keyout developerid.key -out developerid.csr -subj "/emailAddress=ilizarde@mac.com/CN=Ivan
   Lizarde/C=US"` outside the repo, upload it at
   developer.apple.com/account/resources/certificates/add (Developer ID Application),
   download the `.cer`, then `security import` the key and the cer into the login
   keychain and delete the key file. The current certificate expires 2027-12-03. Check with:
   ```bash
   security find-identity -v -p codesigning | grep "Developer ID Application"
   ```
2. **Notary credentials in the keychain.** Use an App Store Connect API key, not an
   app-specific password. App Store Connect → Users and Access → Integrations → App
   Store Connect API → Team Keys → + (access: Developer) → download the `.p8` once.
   Then:
   ```bash
   cd ~/Code/coffee-cup && xcrun notarytool store-credentials coffee-cup-notary --key ~/.private_keys/AuthKey_<KEYID>.p8 --key-id <KEYID> --issuer <ISSUER ID from that page>
   ```
   The key file lives in `~/.private_keys/` (mode 600), never in this repo.

   **Why not the app-specific password.** 2026-11-03: two attempts with a correct,
   freshly made app-specific password for ilizarde@mac.com returned
   `HTTP 401 Invalid credentials`. The API key validated first time. Do not send
   Ivan back to that prompt.

   **The team is `LD587PB2H8`, not `K55TBYNKUC`.** Checked 2026-11-03 against the
   certificate itself (`OU=LD587PB2H8, O=Ivan Lizarde`) and Xcode's account list,
   which says the team is a paid Individual membership. `K55TBYNKUC` in the
   certificate's name is the developer's user id, which is what an individual
   account prints there. The Apple ID on the certificate is `ilizarde@mac.com`.
   An earlier version of this file had both wrong, and `notarytool` with the wrong
   team id fails with an unhelpful "invalid credentials".

## Rules of engagement

- **One click, three menu items.** Feature requests for timers, schedules,
  battery thresholds, and hotkeys are declined by design. The README points
  people to Amphetamine and KeepingYouAwake for those. Coffee Cup's value is
  that there is nothing to configure. Decaf (2026-11-08) was weighed against this
  rule and let in because it serves the same moment (a long job, Mac awake) and adds
  no setting; Ivan made the call knowing it leans on private Apple frameworks.
- **Update the docs in the same commit as the change.** CHANGELOG entry per
  session, newest first, with the *why*.
- **Never `git add -A` here without reading `git status` first.** `build/` and
  `dist/` are ignored, but a DMG dragged in from Finder would not be.

## Load-bearing decisions, with reasons

- **`caffeinate` is launched with `-w <app pid>`.** The command Ivan types is
  `caffeinate -dims`; the app adds `-w` pointing at itself. This ties the
  assertion to the app's lifetime, so a force-quit or crash cannot leave a
  ghost `caffeinate` keeping the Mac awake with no icon to show it. Removing
  `-w` reintroduces that failure. `applicationWillTerminate` also calls
  `terminate()` for the clean-quit path.
- **The menu is attached only for the duration of a right-click.** If
  `statusItem.menu` is set permanently, AppKit shows the menu on *every* click
  and the left-click toggle never fires. `showMenu()` attaches it, calls
  `performClick`, and `menuDidClose` detaches it. Do not "simplify" this into
  a permanent menu.
- **The termination handler checks identity (`caffeinate === finished`).**
  Fast double-clicks can stop an old process and start a new one before the
  old one's handler runs. Without the identity check the handler nils out the
  *new* process reference and the icon says off while caffeinate is running.
- **Icons are SF Symbols rendered as template images, "off" uses
  `appearsDisabled`.** Template images take the menu bar's foreground colour,
  so the same code is white on a dark menu bar and black on a light one.
  Hard-coding grey and white would be invisible against a light menu bar.
- **Starts off, always.** Remembering "on" across launches is how a laptop
  drains overnight after a reboot the user did not notice.
- **Minimum macOS 14.** `cup.and.heat.waves.fill` arrived in SF Symbols 5
  (macOS 14). Dropping the minimum below 14 makes the "on" icon vanish.
- **Development machine runs a macOS 27 beta.** Notarization of builds made
  on beta OSes occasionally fails on Apple's side; if `make notarize` fails
  with no useful log, that is the first suspect.
- **Build system is SwiftPM plus a Makefile, not an Xcode project.** The
  bundle is assembled by hand so the whole pipeline is readable in one file
  and reproducible by anyone with Xcode's command line tools. `SMAppService`
  (Launch at Login) requires a real `.app` bundle, so `swift run` will not
  exercise that feature; use `make dev`.
- **Any key wakes Decaf, and Decaf never fights you for the screen.** Learned
  2026-12-04, when it trapped Ivan: v1.1.0 left only on Caps Lock or Escape, and only
  while its own window had the keyboard; it swallowed every other key; and it pushed
  brightness back to zero every 2 s. Ivan pressed the space bar (nothing), raised the
  brightness (dimmed again), and tapped Caps Lock (Macs ignore a quick Caps Lock tap,
  and the window may not have had focus). Now: any key, anywhere, or the screen
  brightness going up, ends Decaf. Do not bring back a single magic key, a key watch
  that depends on focus, or a timer that re-darkens.
- **Keys are watched system-wide with `CGEventSource.secondsSinceLastEventType`**
  (`keyDown` and `flagsChanged`, combined session), polled every 0.2 s after a 1.5 s
  settle. It needs no permission, does not care which app has focus, and catches Caps
  Lock as a modifier change. Scripted `osascript … key code` presses register too, so
  the whole wake path can be tested without a hand on the keyboard.
- **The black window swallows keys but ignores `flagsChanged`.** It still wakes on
  `keyDown` and keeps the waking key from landing in another app. It must not wake on
  `flagsChanged`: AppKit sends a synthetic one when the app loses focus, so a dialog
  popping up during a render would light the screen (found while fixing the trap).
- **Caps Lock is put back on the way out.** A Caps Lock press that wakes Decaf also
  flips Caps Lock, so Decaf restores the state it found (`IOHIDSetModifierLockState`),
  and once more 0.4 s later in case the flip lands after. On 2026-12-04 a flipped Caps
  Lock is what turned Ivan's password into a lockout.
- **On the way out, the app you were in gets the keyboard back** (the frontmost app
  recorded on the way in). Otherwise focus stays on Coffee Cup, which has no windows.
- **Decaf's brightness calls are private API, guarded.** `DisplayServices` for the
  built-in screen, `CoreBrightness`'s `KeyboardBrightnessClient` for the backlight.
  Each call checks the symbol or selector exists first, so a macOS update that removes
  one leaves Decaf degraded (the black window still covers the screen) rather than
  crashing the app. If auto-brightness ever lifts the screen, Decaf ends; that is
  the price of never fighting a person who turned it up on purpose.
- **Decaf restores the levels it found, not "full".** Ivan's call, 2026-11-08: full
  brightness at night would be a flashbang.
- **Decaf turns Coffee Cup on and leaves it on.** Dark without the assertion is just a
  Mac idling to sleep. Waking returns to plain Coffee Cup, still on.
- **The blink is the Caps Lock light** because it is the only key on a Mac keyboard
  with a light of its own; the backlight is one zone. It is driven through IOHID, which
  needs the keyboard opened, which macOS may gate behind **Input Monitoring**. Privacy
  grants bind to the code signature, so the installed app is signed with Developer ID
  every time; an ad-hoc or Apple Development build would silently lose the grant. If
  the grant is missing, Decaf still runs and only the blink is absent.
- **A crash in Decaf leaves the screen dark.** The brightness keys bring it back. The
  black windows die with the app, and `caffeinate -w` still ends with it.
- **The Makefile asks SwiftPM where the binary is** (`--show-bin-path`). The universal
  build moved from `.build/apple/` to `.build/out/` in a 2026 toolchain; the old
  hard-coded path only kept working on a checkout with a stale `.build`.
- **`hdiutil create` prints a deprecation warning on macOS 27.** It still
  works. Apple's replacement is `diskutil image create`; switch when the
  minimum *build* machine is macOS 26+, and test the DMG mounts on macOS 14.
