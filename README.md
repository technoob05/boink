<p align="center"><img src="assets/banner.png" width="100%" alt="boink: a croissant, a potato and a banh mi with googly eyes jump around a dark screen"></p>

<p align="center">
<a href="https://github.com/technoob05/boink/actions/workflows/tests.yml"><img src="https://github.com/technoob05/boink/actions/workflows/tests.yml/badge.svg" alt="tests"></a>
<a href="https://github.com/technoob05/boink/releases"><img src="https://img.shields.io/github/v/release/technoob05/boink" alt="release"></a>
<img src="https://img.shields.io/badge/macOS-only-black" alt="macOS only">
<img src="https://img.shields.io/badge/packages%20to%20install-0-2bd4a4" alt="no packages to install">
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT licence"></a>
</p>

**Give boink one picture. It becomes a character that jumps across your whole screen when Claude Code fixes failing tests, force-pushes, or runs zero tests.**

[![A photo of a croissant becomes a character, a sandwich holds up a stop sign, a potato celebrates](assets/demo.gif)](demo.mp4)

<p align="center"><sub>A composed demo: real characters from boink over a drawn terminal. Click for the film.</sub></p>

```bash
git clone https://github.com/technoob05/boink && cd boink
python3 boink.py demo                          # see all four moods, leaves your settings alone
python3 boink.py make ~/Desktop/mug.jpg         # any picture you have: your mug, your cat, your lunch
python3 boink.py on                            # let it watch Claude Code
```

No picture at hand? `make "a banh mi sandwich"` lets your own Codex CLI paint one (1 to 3 minutes), and `pet potato` brings a pet from [petdex.dev](https://petdex.dev).

## When does it jump?

| When Claude Code | Your character |
|---|---|
| gets the tests green after they failed | rolls across laughing, confetti |
| fails the tests three times in a row, or hits the usage limit | panics under its own rain cloud |
| runs `git push --force`, `rm -rf ~`, `git reset --hard`, `--no-verify` | jumps in with a stop sign (it warns, it does not block) |
| runs zero tests, or ends with "you're absolutely right" | looks puzzled, question marks |

It stays about 2 to 3 seconds, clicks go straight through it, and it rests 20 seconds between jumps.

![A croissant, a sandwich and a potato in all four moods](art/cast.png)

One picture is enough: the eyes, the mouth, the hop, the tears and the stop sign are drawn by code. Until you make your own, Tin Khoai the potato plays the lead.

**Your picture stays on your Mac.** `make PICTURE` uses Apple's own cut-out model: no account, nothing is sent anywhere. Only `make "WORDS"` (Codex) and `pet` (petdex.dev) use the network.

## Commands

You need macOS, Apple's command line tools (`xcode-select --install`) and Python 3.

```bash
python3 boink.py on            # adds hooks to ~/.claude/settings.json, keeps a copy of the old file
python3 boink.py off           # takes them out again
python3 boink.py hush 60       # quiet for a meeting
python3 boink.py volume 0      # no sound
python3 boink.py who cat       # a drawn cat instead of the potato
```

## Your own character

- boink looks for an animal's or a person's eyes and puts googly eyes there. On a thing it guesses. Wrong place? `make mug.jpg --eyes 0.35,0.3,0.6,0.3` (left x, y, right x, y, from 0 to 1), or `--eyes none`. `--mouth yes` and `--mouth no` work too.
- A picture with one clear thing in it works best. A clear background is kept as it is.
- `boink.py who` picks who plays, for example `who khoai`. Everything you make stays in `~/.boink/clips`.
- Ask before you put googly eyes on a person. Pets from petdex.dev belong to their makers.

## Draw every frame yourself

Put numbered `.png` or `.webp` pictures with a transparent background in `~/.boink/clips/party/` (or `huh`, `sad`, `nope`), and `sound.wav` next to them if you want one.
Tin Khoai, the cat and the sounds here are our own work (his poses were made with an image generator, then cut and animated by code), so they are free to share. Clips from films and the internet belong to other people: keep those on your own machine.

## Does it get annoying?

Replayed over one developer's week, 14,869 shell commands with 239 test runs: 38 jumps, about five a day. 32 were parties.
The replay did not count the 20 second rest or the usage limit.

## Limits

- Claude Code only, and macOS only. `make` needs macOS 14 or newer.
- It reads the command and its output with simple patterns. A command hidden inside quotes (`bash -c "..."`) is not seen.
- Not a safety tool. The stop sign appears while the command runs.
- New: so far it has run on its maker's Mac. If a hook misfires, please [open an issue](https://github.com/technoob05/boink/issues) with a small example, secrets removed.

## Thanks

- The croissant is a [public domain photo by Petr Kratochvil](https://commons.wikimedia.org/wiki/File:Croissant-Petr_Kratochvil.jpg). The sandwich was painted by Codex from the words above.
- [petdex](https://petdex.dev) for the idea of a shared shelf of pets.

## More small tools for coding agents

- [saidonce](https://github.com/technoob05/saidonce) gives Claude back the rules that a compaction summary dropped.
- [babysat](https://github.com/technoob05/babysat) counts how often you type "continue", and why.
- [borrowram](https://github.com/technoob05/borrowram) finishes a job on another machine when your laptop runs out of memory.

Not connected to Anthropic, OpenAI, Apple or petdex. MIT licence.
