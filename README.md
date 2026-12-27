<p align="center"><img src="App/icon.png" width="128" alt=""></p>

<h1 align="center">Brain Fried</h1>

<p align="center">
  <strong>This is your brain. It is an egg.</strong><br>
  Juggle too many apps and agents, and it fries.
</p>

An egg sits in your Mac's menu bar, or by the clock on Windows. The egg is your attention. There is nothing
to fill in and nothing to manage. It watches how you work, and it cooks.

<p align="center"><img src="App/card.png" width="300" alt="A worried egg in a pan over five flames, above a chart of the last ten minutes"></p>

## Install

**Mac**, macOS 14 or later

1. Download **BrainFried.dmg** from the [latest release](https://github.com/miyurusagarage/brain-fried/releases/latest).
2. Open it and drag Brain Fried onto Applications.
3. Open Brain Fried. The egg is in your menu bar.

**Windows**, 10 or 11

1. Download **BrainFriedSetup.exe** from the [latest release](https://github.com/miyurusagarage/brain-fried/releases/latest).
2. Open it. Windows doesn't know it yet, so press **More info**, then **Run anyway**.
3. Press **Install**. The egg is by the clock.

It needs no administrator, and it leaves nothing behind when you uninstall it.

## What cooks it

| | |
| --- | --- |
| **Typing all over the place** | Apps, windows, chats with agents. Two is one job. Give five a minute each and you fry in about ten. |
| **Talking to many agents** | Each chat is its own place, even in one window. |
| **Glancing** | A few seconds somewhere costs more than sticking with it. |
| **Poking it** | Ow. |

**What doesn't:** looking around, and agents working on their own. Run twenty if you like.
It only cooks when you talk to them. A browser tab costs about a third of an app.

Stay in one place and it cools, faster the longer you stay. Step away and it cools
faster still.

## When it burns

Smoke fills every screen. It clears when you take your hands off the keyboard and
mouse for 30 seconds. Touch anything and the count starts again.

**In a real hurry?** Click the egg to open a window. Clicks and typing always
pass through the smoke, so nothing is ever blocked.

## Up close

Click the egg and it leaps out of the menu bar into its pan. Below it are your last
ten minutes: tall bars are busy hands, colours are where they were. One long block is
focus. Confetti is not. Click anywhere else, or press Esc, and it hops back.
Hold ⌘ and drag to move it along the menu bar.

**Telling chats apart** needs one yes from you on a Mac, and nothing on Windows. The egg asks the first time you open it:
press **Turn it on** and it shows you which button to press and which switch to flip. Your
Mac calls this Accessibility, and says it lets an app "control this computer". The egg only
looks at which chat is open. A red dot on the egg means it is still waiting for an answer,
and **Not now** makes it stop asking.

It works in Claude and Codex, and for tabs in Safari, Chrome, Edge, Brave and Vivaldi.
Without it the egg guesses who you are talking to from which agent wakes up. On Windows it also
tells the tabs of Windows Terminal apart.

## More than one computer

You have one brain, so your computers can share one egg. Typing on one is not a break from
the other, and when it burns, it burns on all of them.

They meet at a small service that you run yourself: see [Service](Service/README.md). It
makes a link. Open that link on each computer, Mac or Windows, and that is all. Until you do, none of this exists.

## Build it

For the Mac you need Xcode 16 or later. For Windows you need the .NET SDK, on either system.

```bash
./build.sh run
dotnet build Windows -c Release
```

Each is one small native app with no dependencies. A calm egg uses about 0.2% of
one CPU core.

## Privacy

It reads which app and window are in front, how many keys, clicks and scrolls you
make (never which keys), and how busy known agent processes are (Claude Code, Codex,
Gemini, OpenCode, Aider, Amp, Cursor). To find the ones that run on Node or Python, it
looks at which script was started. That needs no permissions, and none of it says what you
type or what is on screen.

With Accessibility it also reads the title of the Claude or Codex window, which is the name
of the open chat. It turns that into a number at once and forgets the name. In a browser it
sees that the tab changed, and never reads its title, its address or the page.

On Windows it reads which app and window are in front, how many keys and clicks you make, and
that the tab changed. Windows tells it that a key went down, and it never asks which. It looks at
the title of the Claude or Codex window in the same way, and at the first character of a terminal's
title, which is where agents put their mark.

All of that stays in memory. Only today's burnt count, your answer about chats, that the
egg has said hello, and its place in the menu bar are saved.

No network, unless you share your egg. Then your own service, and nobody else, hears that
you typed or switched, and how much. Apps, windows and chats go as scrambled codes that it
can't turn back into names. The link holds the key, so treat it like a password. The screen
button in the card turns sharing off.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues privately as
described in [SECURITY.md](SECURITY.md).
