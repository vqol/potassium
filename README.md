# potassium

one app that makes a mac nicer to use. free, native, no account.

this is version 0.1: a launcher you open with one key, and its settings. the notch, clipboard history, lock screen, ai and extensions come later, and are marked "soon" inside the app.

## install

needs macos 26 or later and a mac with apple silicon.

```bash
curl -fsSL https://raw.githubusercontent.com/vqol/potassium/main/install.sh | bash
```

it's always wise to read a script before you run it. to do that:

```bash
curl -fsSLO https://raw.githubusercontent.com/vqol/potassium/main/install.sh
```

```bash
less install.sh
```

```bash
bash install.sh
```

it checks your mac, offers to install apple's free developer tools if you don't have them, builds the latest release on your mac, and puts it in applications. it doesn't use sudo. run it again to update.

the first time, it makes a certificate called `potassium local signing` in your login keychain. it signs this app and nothing else. because the signature stays the same, macos remembers your permissions between updates.

## what it does

press **⌥ space**. you can switch to ⌘ space, a double-tap of ⌘, or keys of your own.

- **apps**: open, new window, recent files, show in finder, quit, force quit
- **files**: search by name or inside files, preview, browse with `~/`
- **windows and menus**: switch to any window, run any menu command of the app you're in
- **sums**: `15% of 240`, `5 ft in cm`, `50 usd to gbp`, `time in tokyo`, `days until 25 dec`
- **emoji and symbols**: a picker, your own keywords, skin tones, and `:smile` in any app if you switch it on
- **mac things**: lock, sleep, restart, volume, play and skip, dark mode, hidden files, eject, empty the bin
- **the web**: type an address to open it, or send what you typed to a search

⌘K shows what else you can do with the selected thing. from there you can give it a short name, a shortcut of its own, or keep it on the home screen.

links work too: `potassium://run/command:emoji`, `potassium://open?q=hello`, `potassium://settings/shortcuts`.

## permissions

it asks for one only when something needs it, and says why.

| permission | what for |
|---|---|
| accessibility | switching windows, menu search, new window, typing emoji into apps, double-tap ⌘ |
| automation | emptying the bin, skipping through a song, restart, shut down, log out |
| files and folders | previews and browsing in desktop, documents and downloads |

## privacy

no account and no tracking. what you pick is remembered on your mac, to put it first next time. you can clear it in settings.

two things use the network, and each has a switch:

- **currency rates**, from the european central bank, only when you type a currency sum. the sum isn't sent.
- **update check**, asks github for the latest version once a day.

file search uses the index spotlight keeps. if you've switched that off, it looks through your folders instead, which is slower and only reads plain text files.

## build it yourself

```bash
./install.sh --here
```

- `scripts/build.sh` makes `build/Potassium.app`. `CONFIG=debug scripts/build.sh` is quicker while you work on it.
- `scripts/test.sh` runs the tests.

there's no xcode project. it's a swift package, and apple's command line tools are enough.

## remove it

quit it, then delete these:

- `Potassium.app` in applications
- `~/Library/Application Support/Potassium`
- `~/Library/Preferences/com.vqol.potassium.plist`
- the `potassium local signing` certificate, in keychain access

developed by [atmoss](https://github.com/vqol)
