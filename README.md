<p align="center">
  <a href="#hear-13-real-switches"><img src="docs/hero-en.webp" width="100%" alt="A MacBook in a dark room. Each typed letter flashes the keyboard and sends a wave of color up the screen."></a>
</p>

<h1 align="center">Keyrora</h1>

<p align="center">
  <b>Your MacBook lights up as you type.</b><br>
  Every key flashes the keyboard backlight, sends a wave of color up the screen<br>
  and can sound like a real mechanical switch.
</p>

<p align="center">
  <a href="https://github.com/ogabek0201/keyrora/releases/latest"><b>Download for Mac</b></a>
  &nbsp;&nbsp;&nbsp;
  <a href="https://ogabek0201.github.io/keyrora/"><b>Try it in your browser</b></a>
  &nbsp;&nbsp;&nbsp;
  <a href="#hear-13-real-switches"><b>Watch with sound</b></a>
  &nbsp;&nbsp;&nbsp;
  <a href="README.ru.md"><b>По-русски</b></a>
</p>

<p align="center"><sub>The pictures and the video are animations. They use the app's own effect formulas, colors and switch recordings.</sub></p>

## Pick a look

| Wave | Sparks |
|:---:|:---:|
| <img src="docs/wave.webp" width="420" alt="Rings of color rise above each pressed key"> | <img src="docs/sparks.webp" width="420" alt="Sparks fly up from each pressed key"> |
| **Glow** | **Music** |
| <img src="docs/glow.webp" width="420" alt="Soft light swells above each pressed key"> | <img src="docs/music.webp" width="420" alt="The keyboard backlight pulses with the bass while the screen stays clear"> |

- **It follows your hands.** The effect starts right above the key you pressed, and Return, Space and Delete have their own.
- **It heats up.** The faster you type, the bigger and brighter it gets.
- **It keeps the beat.** Turn on Music and the keyboard pulses with the bass. The screen stays clear, and it pauses while you watch video.
- **It stays out of the way.** Clicks pass straight through, and your own backlight brightness comes back when you stop.

There are four color themes: Neon, Ocean, Sunset and White.

## Hear 13 real switches

Turn the sound on. You'll hear Holy Panda, Topre, Blue Alps, Buckling Spring and four more.

https://github.com/user-attachments/assets/048a5ef6-5f44-48ac-a8ee-e99fb7de2f66

Every switch has separate press and release recordings. All but Cherry MX Blue also have their own Space and Return.

| Tactile | Clicky | Linear |
|---|---|---|
| Holy Panda | Cherry MX Blue | Cherry MX Black |
| Topre | Kailh Box Navy | NovelKeys Cream |
| Cherry MX Brown | Blue Alps | Gateron Black Ink |
| | Buckling Spring | Gateron Red Ink |
| | | Alpaca |
| | | Turquoise Tealios |

Three synthesized sounds are included too: Thock, Click and Pop.

## Let your scripts light it up

Start a long build, look away, and the keyboard tells you when it's done:

```sh
npm run build && open -g keyrora://done || open -g keyrora://error
```

`done` glows green, `error` red, and `attention` blinks orange when something needs you.

<details>
<summary><b>Use it with Claude Code</b></summary>

Add this to `~/.claude/settings.json`, and the keyboard lights up when Claude finishes or needs you:

```json
{
  "hooks": {
    "Stop": [{ "hooks": [{ "type": "command", "command": "pgrep -xq Keyrora && open -g keyrora://done || true" }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "pgrep -xq Keyrora && open -g keyrora://attention || true" }] }]
  }
}
```

</details>

There's also a Pomodoro timer. The keyboard breathes softly when it's time to switch.

## Make it yours

<img src="docs/settings-en.png" width="100%" alt="Keyrora settings: effect, colors, brightness, size and speed on the left, switch sounds and music on the right">

## Install

You need an Apple silicon Mac with macOS 15 or later.

1. Download the zip from [Releases](https://github.com/ogabek0201/keyrora/releases/latest), unzip it and move Keyrora to Applications.
2. Open it. Keyrora isn't notarized by Apple yet, so macOS blocks the first launch. Go to
   **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
3. Turn on Keyrora in **System Settings → Privacy & Security → Input Monitoring**. If macOS closes the app, open it again.
4. Look for the K key in the menu bar. It's filled in when everything works.

Tested on a MacBook Pro (M5) with macOS 27, and on virtual Macs with macOS 15 and 26, which have no backlit keyboard.
If you try it on another MacBook, please open an issue: quit Keyrora and paste the output of
`/Applications/Keyrora.app/Contents/MacOS/Keyrora --selftest`.

## Your typing stays yours

- Keyrora reads key presses but can't change them. It uses a key's position to place the effect, then forgets it.
- It saves only daily counts and your best speed, on your Mac.
- Music mode is off until you turn it on. It reads bass levels from system audio in memory, only while something is playing.
  It never uses the microphone and never records.
- There is no networking code.

## What it costs your Mac

Share of one CPU core on a MacBook Pro (M5), typing 7 keys per second on an otherwise still screen:

| | Keyrora | WindowServer (macOS drawing the screen) |
|---|---|---|
| Not typing | 0.01% | 1-4%, same as without Keyrora |
| Wave, plugged in, 60 fps | 0.8% | 35% |
| Wave, on battery, 30 fps | 0.6% | 21% |
| For comparison: one moving dot, 60 fps | | 19-25% |

Most of the cost is macOS refreshing the screen at all. Nothing is drawn when you aren't typing,
and on battery Keyrora switches to 30 fps by itself.

## Good to know

- **The backlight is white.** MacBook keyboards have one white zone, so the colors are on the screen, not under the keys.
- **A macOS update could break the flashes.** They use a private Apple framework (`CoreBrightness`), which also rules out
  the Mac App Store. Screen effects and sounds don't depend on it.

## Build it yourself

You only need the Command Line Tools (`xcode-select --install`).

```sh
./build.sh install                                            # build and put it in Applications
/Applications/Keyrora.app/Contents/MacOS/Keyrora --selftest   # quit Keyrora first: 94 checks, 91 without a backlight
/Applications/Keyrora.app/Contents/MacOS/Keyrora --stress 60  # random actions for a minute
```

Local builds are ad-hoc signed, so macOS asks for permissions again after each rebuild.
To avoid that, run `Tools/make-signing-key.sh` once before building.

## Thanks

Switch recordings come from [kbsim](https://github.com/tplai/kbsim) by Thomas Lai ([MIT](Resources/Sounds/LICENSE-kbsim.txt)).
[KeyGlow](https://github.com/0xroachyeth/KeyGlow), [MagicKey](https://github.com/XiaoSong1223/MagicKey) and
[KBPulse](https://github.com/EthanRDoesMC/KBPulse) also animate the MacBook backlight.

Keyrora is free and open source under the [MIT License](LICENSE).
