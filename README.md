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

press **⌥ space**. type like a normal person. it gets it.

<a href="media/ask.mp4"><img src="media/ask.webp" alt="typing create a timer for 3 mins, then the timer running"></a>

yeah it does money too

<a href="media/sums.mp4"><img src="media/sums.webp" alt="typing 50 usd to gbp and getting the answer"></a>

<sub>click any clip for the full video</sub>

**ok so what's annoying you rn**

<details>
<summary>i keep burning my pasta</summary>
<br>

`10 minute pasta timer`

it sits in your notch and shouts when it's done.
</details>

<details>
<summary>my mac keeps falling asleep</summary>
<br>

`keep my mac awake for 2 hours`

that's it. that's the feature.
</details>

<details>
<summary>i copied something and lost it</summary>
<br>

`clipboard history`

everything you copied is there. stuff from your password manager isn't.
</details>

<details>
<summary>i need a terminal for like 4 seconds</summary>
<br>

`terminal`

a real one, inside the launcher, with tabs. the tabs save.
</details>

<details>
<summary>i don't know what a word means</summary>
<br>

`what does ephemeral mean`

you never have to see the dictionary app again.
</details>

<details>
<summary>this download is taking forever</summary>
<br>

paste the link in the launcher. watch it fill up. the percent sits in your notch while you do other stuff.
</details>

<details>
<summary>i deleted an app but its junk is still here</summary>
<br>

`uninstall an app`

it finds what the app left behind and bins that too.
</details>

<details>
<summary>i have 4 different ai apps open</summary>
<br>

`ask ai`

claude, chatgpt, gemini, ollama. one box. your claude code and codex chats are in there too.
</details>

<br>

<h2 id="v">v</h2>

for the void at the top of your screen. put your mouse on it.

<a href="media/notch.mp4"><img src="media/notch.webp" alt="the notch opening into a player with lyrics, then a system overview, then closing"></a>

music. lyrics word by word. files you drop on it. timers. how hot your mac is. mic mute.

then it goes back to being a notch.

<br>

<h2 id="cmd">⌘</h2>

pages that move for no reason. (the reason is it looks sick)

**when it rains, it rains on the window**

<a href="media/rain.mp4"><img src="media/rain.webp" alt="the weather page with rain running down the glass"></a>

**when it charges, it fills up**

<a href="media/charging.mp4"><img src="media/charging.webp" alt="the battery page, a tank with waves and bubbles in it"></a>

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

she's drawn by hand. she lives in the app. she's not impressed by you.
</div>
</details>
</details>
</details>
</details>

<br>

<div align="center">
<sub>the song is putthison by bunii, go listen. the cover and words on screen are stand-ins. the weather's fake too.<br>made by <a href="https://github.com/vqol">atmoss</a></sub>
</div>
