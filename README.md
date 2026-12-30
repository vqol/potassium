<div align="center">

<img src="media/logo.png" width="190" alt="potasa, the face of potassium">

# potassium

potassium is a lightweight, native mac app that gives you a launcher, a live notch, a better lock screen and ai chats in one place.

[install](#install) · [windows](#windows) · [launcher](#launcher) · [notch](#notch) · [ask ai](#ask-ai) · [store](#store) · [wallpapers](#wallpapers) · [privacy](#privacy)

<img src="media/hero.jpg" alt="the notch playing a song above the launcher's weather page">

</div>

potassium replaces the handful of small apps most people run side by side: a launcher, a music notch, a clipboard manager, a download manager, a timer. it's written in swift, it sits at around 0% cpu when you're not using it, and any feature you switch off isn't loaded at all.

## install

you need macos 26 or later and a mac with apple silicon. the installer builds the app on your mac, which takes two or three minutes.

```bash
curl -fsSL https://raw.githubusercontent.com/vqol/potassium/main/install.sh | bash
```

<a href="media/install.mp4"><img src="media/install.webp" alt="the installer building potassium in a terminal"></a>

<sub>most of the build is cut from this clip.</sub>

then press **⌥ space**.

<details>
<summary>install from a clone instead</summary>
<br>

```bash
gh repo clone vqol/potassium && cd potassium && ./install.sh --here
```

add `--plain` for text only.
</details>

<details>
<summary>download a built app instead</summary>
<br>

every version is on the [releases page](https://github.com/vqol/potassium/releases/latest) as a zip. it isn't notarized by apple, so macos blocks it the first time. move it to applications, then run this and open it:

```bash
xattr -dr com.apple.quarantine /Applications/Potassium.app
```

or open it once, then allow it in system settings, privacy & security.
</details>

## windows

there's an early windows version. it has the launcher: apps, open windows, files, plain sentences, timers, keep awake, sums, units, currency, colours, emoji, clipboard history and about 50 commands. it's native too, and shares its brain with the mac app. the notch, lock screen, ai chats, terminal and store are still mac only.

you need 64 bit windows 10 (1809) or later. in powershell:

```powershell
irm https://raw.githubusercontent.com/vqol/potassium/main/install.ps1 | iex
```

then press **alt space**. if another app has that, it picks the next free one and tells you. you can change it in potassium's settings.

<details>
<summary>more about the windows version</summary>
<br>

- the installer needs a release with a windows build in it, and says so if there isn't one yet.
- it isn't signed, so windows may warn you if you download the zip from the [releases page](https://github.com/vqol/potassium/releases) yourself.
- clipboard history is off until you turn it on, skips password managers, and is forgotten when potassium quits.
- it only goes online for currency rates, and for pages and searches you open.
- to build it, install [swift 6.2](https://www.swift.org/install/windows), then run `scripts\windows-build.ps1`. `scripts\windows-try.ps1` tries it out.
- to remove it, turn off "start with windows", quit it, then delete `%LOCALAPPDATA%\Programs\Potassium`, `%APPDATA%\Potassium` and its start menu shortcut.
</details>

## launcher

one shortcut opens your apps, files, open windows and over 60 commands. it also understands plain sentences. that's worked out on your mac, without ai.

<a href="media/ask.mp4"><img src="media/ask.webp" alt="typing a sentence that starts a named five minute timer"></a>

anything still running, like a timer or a download, stays pinned to the top until it's done.

| type | result |
|---|---|
| `20 min nap` | a 20 minute timer named nap |
| `keep my mac awake for 2 hours` | sleep is blocked for 2 hours |
| `50 usd to gbp` | converted with daily rates |
| `#ff8800 to hsl` | the same colour as hex, rgb or hsl |
| `set the volume to 40%` | volume at 40% |
| `what does ephemeral mean` | the definition, inside the launcher |
| `copy text from the screen` | drag over anything to copy its text |
| `uninstall an app` | removes the app and the files it left behind |

### terminal

a real shell inside the launcher, with full keyboard and mouse support. tabs are saved, and each one takes the name and icon of the program it's running.

<a href="media/terminal.mp4"><img src="media/terminal.webp" alt="a command running in the launcher's terminal"></a>

### downloads

paste a link to start a download. you can pause and resume, and the graph shows how much of your speed each file is using. with the launcher closed, progress shows in the notch.

<a href="media/loads.mp4"><img src="media/loads.webp" alt="three downloads under a live speed graph"></a>

### dictionary and screen time

definitions open in their own page. screen time shows where your day went and can remind you to take a break. it's off by default, and the data stays on your mac.

<img src="media/more.jpg" alt="the dictionary page next to the screen time page">

## notch

closed, the notch shows the cover, the current lyric, and bars that follow the sound. point at it and it opens into a full player, with lyrics timed word by word.

<a href="media/notch.mp4"><img src="media/notch.webp" alt="the notch opening into the music player and closing again"></a>

it has four more pages:

<img src="media/pages.jpg" alt="the shelf, at a glance, system and tools pages">

| page | what it's for |
|---|---|
| shelf | hold files while you move between apps, or airdrop them |
| at a glance | weather, batteries and ai usage |
| system | processor, graphics, memory, heat, network and disk |
| tools | timer dial, volume, brightness and eight quick actions |

volume, brightness, charging and headphones show in the notch too. on a mac without a notch, it hides at the top of the screen.

the same player and lyrics are available on the lock screen.

## weather and batteries

the weather page draws the sky outside in 3d: clouds, rain, snow, sun. the battery page fills up as your mac charges.

<table>
<tr>
<td width="50%"><a href="media/rain.mp4"><img src="media/rain.webp" alt="rain running down the weather page"></a></td>
<td width="50%"><a href="media/charging.mp4"><img src="media/charging.webp" alt="the battery page filling up"></a></td>
</tr>
</table>

## ask ai

claude, chatgpt, gemini, openrouter and ollama in one place, with saved chats. your claude code and codex sessions are in the same list, so you can pick one up where you left it. when an agent asks to run something, you can allow or deny it from the launcher or the notch.

claude code uses the login already on your mac. other providers use your own key, stored in your keychain.

## store

extensions and themes, inside the app. type `store` in the launcher and press return to get one.

<img src="media/store.webp" alt="the store in settings, with its extensions">

an extension can show a live card in the launcher, the notch or on the lock screen, and some can search as you type. each one lists the sites it talks to and can't reach anything else, or your files.

### make your own

extensions are a few lines of javascript. press `start one` in settings, extensions, and you get one that already works:

```js
potassium.panel(async () => {
  const reply = await fetch("https://api.github.com/repos/swiftlang/swift")
  const repo = await reply.json()
  return [{ name: repo.full_name, detail: "stars", value: repo.stargazers_count }]
})
```

[the sdk](sdk) explains the rest. to put yours in the store, add its folder to [store](store) in a pull request. a theme is one small json file.

## wallpapers

nine wallpapers made for potassium, 3840 × 2400. click one for the full size.

<table>
<tr>
<td width="33%" align="center"><a href="wallpaper/silver.jpg"><img src="wallpaper/small/silver.jpg" alt="silver"></a><br><sub>silver</sub></td>
<td width="33%" align="center"><a href="wallpaper/glacier.jpg"><img src="wallpaper/small/glacier.jpg" alt="glacier"></a><br><sub>glacier</sub></td>
<td width="33%" align="center"><a href="wallpaper/lilac.jpg"><img src="wallpaper/small/lilac.jpg" alt="lilac"></a><br><sub>lilac</sub></td>
</tr>
<tr>
<td width="33%" align="center"><a href="wallpaper/ember.jpg"><img src="wallpaper/small/ember.jpg" alt="ember"></a><br><sub>ember</sub></td>
<td width="33%" align="center"><a href="wallpaper/moss.jpg"><img src="wallpaper/small/moss.jpg" alt="moss"></a><br><sub>moss</sub></td>
<td width="33%" align="center"><a href="wallpaper/banana.jpg"><img src="wallpaper/small/banana.jpg" alt="banana"></a><br><sub>banana</sub></td>
</tr>
<tr>
<td width="33%" align="center"><a href="wallpaper/bloom.jpg"><img src="wallpaper/small/bloom.jpg" alt="bloom"></a><br><sub>bloom</sub></td>
<td width="33%" align="center"><a href="wallpaper/fluted.jpg"><img src="wallpaper/small/fluted.jpg" alt="fluted"></a><br><sub>fluted</sub></td>
<td width="33%" align="center"><a href="wallpaper/halo.jpg"><img src="wallpaper/small/halo.jpg" alt="halo"></a><br><sub>halo</sub></td>
</tr>
</table>

or type `wallpapers` in the launcher and press return on the one you want. they aren't part of the app: each one is downloaded from [this folder](wallpaper) when you pick it.

<a href="media/wallpapers.mp4"><img src="media/wallpapers.webp" alt="choosing a wallpaper in the launcher"></a>

## also included

| | |
|---|---|
| **clipboard history** | searchable, off by default, skips password managers |
| **notes** | a small floating window that saves as you type |
| **mirror** | a camera check in the menu bar, with photos and video |
| **mini browser** | open a link without leaving the launcher |
| **snippets and quicklinks** | short names for text and links you use a lot |
| **small tools** | qr codes, passwords, json, colour picker, speed test |
| **themes** | colours, transparency, grain, corners, moving backgrounds |
| **raycast import** | brings your settings across during setup |

## privacy

no account and no tracking. these features use the internet:

| what | who it talks to |
|---|---|
| lyrics (off until you turn them on) | lrclib gets the song name and artist |
| weather | open-meteo gets your city |
| words | dictionaryapi.dev gets the word |
| money | the european central bank. your sum isn't sent |
| ai | whichever ai you picked |
| updates | github, once a day |
| wallpapers | github, when you open that page |
| store | github, when you open it |
| extensions you get | only the sites each one lists |

downloads, web searches and pages you open also go online, as you'd expect.

<details>
<summary><b>permissions</b></summary>
<br>

each one is asked for the first time a feature needs it.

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
<summary><b>build from source</b></summary>
<br>

you only need apple's command line tools, not xcode.

```bash
CONFIG=debug scripts/build.sh
```

```bash
scripts/test.sh
```

to release a new version, change the number in `VERSION` and push to `main`. [github actions](.github/workflows/release.yml) runs the tests, builds the app and publishes it.
</details>

<details>
<summary><b>uninstall</b></summary>
<br>

quit potassium, then delete:

- `Potassium.app` in applications
- `~/Library/Application Support/Potassium`
- `~/Library/Preferences/com.vqol.potassium.plist`
- the `potassium local signing` certificate in keychain access
</details>

## license

[gpl 3](LICENSE)

<br>

<details>
<summary>don't open this</summary>
<br>
<details>
<summary>i said don't</summary>
<br>
<details>
<summary>potasa's sleeping</summary>
<br>
<details>
<summary>bro</summary>
<br>
<div align="center">
<img src="media/her.png" width="240" alt="potasa, unimpressed">

you woke potasa up.

she lives in the app. she's not impressed by you.
</div>
</details>
</details>
</details>
</details>

<br>

<div align="center">
<sub>made by <a href="https://github.com/vqol">atmoss</a> · song in the clips: putthison by bunii · other content shown is sample data</sub>
</div>
