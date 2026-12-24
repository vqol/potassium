<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/eyes-dark.svg">
  <img src="media/eyes-light.svg" width="150" alt="two sleepy eyes, blinking">
</picture>

# potassium

your mac but it's actually alive

<img src="media/hero.jpg" alt="the notch playing a song, and the launcher with rain running down it">

**press a key**

<a href="#space"><img src="media/key-space.png" height="92" alt="space: the launcher"></a>
<a href="#v"><img src="media/key-v.png" height="92" alt="v: the notch"></a>
<a href="#cmd"><img src="media/key-cmd.png" height="92" alt="command: live pages"></a>
<a href="#opt"><img src="media/key-opt.png" height="92" alt="option: get it"></a>
<a href="#her"><img src="media/key-her.png" height="92" alt="her"></a>

<sub>launcher · notch · live pages · get it · don't</sub>

</div>

<br>

<h2 id="space">space</h2>

press **⌥ space** and a box opens. it finds your apps and files, does sums, runs stuff, and understands normal sentences. no ai needed for that part, it's worked out on your mac.

<a href="media/ask.mp4"><img src="media/ask.webp" alt="typing 5 minute nine vicious listening sesh, which starts a 5 minute timer with that name"></a>

i typed "5 minute nine vicious listening sesh" and it made a 5 minute timer called that. anything still going gets pinned to the top, so you can check on it or kill it.

**stuff you can literally type**

| type this | you get |
|---|---|
| `3m` | a 3 minute timer |
| `keep my mac awake for 2 hours` | a mac that stays awake for 2 hours |
| `50 usd to gbp` | the answer, enter copies it |
| `set the volume to 40%` | volume at 40 |
| `what does ephemeral mean` | the meaning, right there |
| `:fire` | 🔥 |
| `switch windows` | every window you have open |
| `copy text from the screen` | drag over anything, get the words |
| `test internet speed` | a live graph of your suffering |
| `uninstall an app` | the app gone, plus the junk it left behind |

<a href="media/sums.mp4"><img src="media/sums.webp" alt="typing 50 usd to gbp and getting the answer"></a>

<sub>click any clip for the full video</sub>

### a real terminal

type `terminal`. it's an actual shell, not a fake one. arrow keys, clicking and colours all work. tabs save, and each tab renames itself to whatever's running in it.

<a href="media/terminal.mp4"><img src="media/terminal.webp" alt="running cowsay in the launcher's terminal: a cow saying potassium on top"></a>

### downloads

paste a link. every file gets its own colour and its own bar, and the graph is all of them stacked up. pause one, carry on later. when you close the launcher, the percent moves up into your notch.

<a href="media/loads.mp4"><img src="media/loads.webp" alt="three downloads filling up under a live speed graph"></a>

### words and screen time

look a word up without leaving what you're doing. see which apps ate your day, and get a nudge to take a break. screen time is off until you turn it on and never leaves your mac.

<img src="media/more.jpg" alt="the dictionary page, and the screen time page">

### ask ai

claude, chatgpt, gemini, openrouter or ollama, one box. your chats save. your claude code and codex sessions show up in the same list, so you can carry one on from here. when it wants to run something, you allow it or don't, from the launcher or the notch.

claude code uses the login you already have. anything else needs your own key, kept in your keychain.

<details>
<summary><b>everything else in there</b></summary>
<br>

- **clipboard history.** everything you copied. stuff from your password manager isn't kept. off until you turn it on
- **notes.** a small window that floats and saves as you type
- **mirror.** check your face before a call. takes photos and videos too
- **mini browser.** look at a link without opening a whole browser
- **snippets and quicklinks.** type short, get long
- **tiny tools.** qr codes, passwords, format json, change case, colour picker, your ip, count words
- **mac stuff.** dark mode, empty bin, eject disks, hide desktop icons, lock the keyboard so you can clean it
- **shortcuts.** give anything a hotkey or a nickname
- **raycast import.** bring your settings over when you set it up
</details>

<br>

<h2 id="v">v</h2>

for the void at the top of your screen. put your mouse on it.

<a href="media/notch.mp4"><img src="media/notch.webp" alt="the notch opening into a player with the cover, controls and lyrics, then closing"></a>

closed, it shows the cover, bars that move to the real sound, and the line being sung. open, you get the full player and lyrics that light up word by word. click a line to jump to it. click the cover to make it big.

there are four more pages in there:

<img src="media/pages.jpg" alt="four notch pages: the shelf with files, weather and battery, system dials, and quick tools">

- **shelf.** drop files on the notch, drag them out somewhere else later. or airdrop them. downloads show up here too
- **at a glance.** weather, battery, whatever you pin
- **system.** cpu, gpu, memory, heat, internet, disk
- **tools.** spin the dial for a timer, volume, brightness, keep awake, grab text, snip

it also pops out for volume, brightness, charging, airpods and timers. and there's a mic mute button, for when your mum walks in.

no notch on your mac? it still works, it just hides at the top.

**lock screen too.** cover, controls and lyrics, on the actual lock screen.

<br>

<h2 id="cmd">⌘</h2>

pages that move for no reason. (the reason is it looks sick)

### weather

real 3d sky that matches outside. clouds if it's cloudy, at cloud level. if it's raining, it's hitting the window and running down it.

<a href="media/rain.mp4"><img src="media/rain.webp" alt="the weather page with rain running down the glass"></a>

### batteries

your battery is a tank. it fills up while you charge, with waves and bubbles.

<a href="media/charging.mp4"><img src="media/charging.webp" alt="the battery page, a tank with waves and bubbles in it"></a>

### make it yours

themes, accent colours, how see-through it is, how much grain, moving backgrounds, round or sharp corners. drag your pages around on the home screen, one per row or two side by side. and every feature has an off switch. off means it isn't even loaded, not just hidden.

<br>

<h2 id="opt">⌥</h2>

needs macos 26 and an apple silicon mac. it builds itself on your mac, takes a minute or two.

```bash
gh repo clone vqol/potassium
```

```bash
cd potassium && ./install.sh --here
```

now press **⌥ space**.

<details>
<summary>is it watching me</summary>
<br>

no. no account, no tracking, no server of mine.

some stuff needs the internet to work, so here's all of it:

| what | who it talks to |
|---|---|
| lyrics (off until you turn them on) | lrclib gets the song name and artist |
| weather | open-meteo gets your city |
| words | dictionaryapi.dev gets the word |
| money | the european central bank. your sum isn't sent |
| ai | whichever ai you picked |
| updates | github, once a day |

plus anything you download, search or open yourself.
</details>

<details>
<summary>why does it want permissions</summary>
<br>

it only asks when you use something that needs one.

| permission | what for |
|---|---|
| accessibility | switching windows, typing into other apps |
| automation | controlling your music, restart, emptying the bin |
| files | finding your files |
| audio | making the little bars move to your song. nothing is recorded |
| calendar | your next event |
| camera and mic | the mirror, and videos you take with it |
| screen recording | showing the ai a bit of your screen |
</details>

<details>
<summary>i wanna mess with the code</summary>
<br>

swift. no xcode project, just apple's command line tools.

```bash
CONFIG=debug scripts/build.sh
```

```bash
scripts/test.sh
```
</details>

<details>
<summary>get it off my mac</summary>
<br>

rude. quit it, then delete these:

- `Potassium.app` in applications
- `~/Library/Application Support/Potassium`
- `~/Library/Preferences/com.vqol.potassium.plist`
- the `potassium local signing` certificate in keychain access
</details>

<br>

<h2 id="her">her</h2>

<details>
<summary>don't open this</summary>
<br>
<details>
<summary>i said don't</summary>
<br>
<details>
<summary>she's sleeping</summary>
<br>
<details>
<summary>bro</summary>
<br>
<div align="center">
<img src="media/her.png" width="240" alt="her, unimpressed">

you woke her up.

she lives in the app. she's not impressed by you.
</div>
</details>
</details>
</details>
</details>

<br>

<div align="center">
<sub>the song is putthison by bunii, go listen. the weather, files and screen time in the clips are made up.<br><a href="LICENSE">gpl 3</a>. do what you want with it, just keep it open too.<br>made by <a href="https://github.com/vqol">atmoss</a></sub>
</div>
