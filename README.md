# Coffee Cup

A one-click menu bar switch that keeps your Mac awake.

Grey cup: your Mac sleeps normally. White cup with steam: it stays awake.
Click to switch.

Need the Mac awake but the screen dark, say for a long transfer or render?
Right-click and choose **Decaf**. The screen and keyboard light go off, the
Caps Lock light blinks 1-2-3 so you know it is still on. Press **any key** (that
blinking Caps Lock is the natural one) or turn the brightness up, and everything comes
back the way it was.

Under the hood it runs the same `caffeinate -dims` command you would type in
Terminal, and stops it when you click again or quit.

## Install

[Download Coffee Cup](https://github.com/mrivanlizarde/coffee-cup/releases/latest/download/CoffeeCup-1.1.1.dmg),
open the DMG, and drag the cup into **Applications**. Open it once from there and a
grey cup appears at the right side of your menu bar. Right-click it and turn on
**Launch at Login** if you want it there every day.

It is signed with an Apple Developer ID and notarized by Apple, so it opens like
any other Mac app. Needs macOS 14 or later.

Prefer to build it yourself? You need Apple's command line tools (run
`xcode-select --install` once if you've never built anything):

```bash
git clone https://github.com/mrivanlizarde/coffee-cup.git
cd coffee-cup
make install
```

## Use

| Action | Result |
|---|---|
| Left-click the cup | Toggle awake on or off |
| Right-click (or Control-click) | Menu: **Decaf**, **Launch at Login**, **Quit** |
| Decaf | Screen and keyboard dark, Mac awake. Press **any key** to come back |
| Hover | Tooltip tells you the current state |

Coffee Cup always starts **off**. It never remembers an "on" state across a
restart, so a forgotten switch cannot drain a laptop overnight.

In Decaf the screen is dark but not locked: anyone who presses a key gets the Mac
as you left it. macOS may ask once for **Input Monitoring** so the Caps Lock light can
blink; Decaf works without it, just with no blink.

## What it does not do

These are limits of macOS and the `caffeinate` command itself, not bugs.

- **Closing the lid still puts a laptop to sleep.** No app can prevent that
  without a kernel extension. Keep the lid open.
- **On battery, the Mac may still sleep when idle.** The `-s` flag only holds
  the system awake while on AC power. Display and disk are still kept awake.
- **No timer, no schedule, no battery threshold.** If you want those,
  [Amphetamine](https://apps.apple.com/app/amphetamine/id937984704) or
  [KeepingYouAwake](https://github.com/newmarcel/KeepingYouAwake) have them.
  Coffee Cup exists to have none of them.

## Requirements

macOS 14 Sonoma or later. Universal binary for Apple Silicon and Intel.

## Tip jar

Coffee Cup is free and stays free. If it kept your Mac awake through something
that mattered, you can buy me a coffee: [buymeacoffee.com/mrivanlizarde](https://buymeacoffee.com/mrivanlizarde).

## License

MIT. See [LICENSE](LICENSE).
