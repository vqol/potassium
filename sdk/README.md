# make an extension

an extension is a folder with two files: `extension.json` says what it is, `main.js` does the work. it's plain javascript. there's nothing to install and nothing to build.

## start

in potassium, open settings, extensions, and press **start one**. you get a working extension in

```
~/Library/Application Support/Potassium/my extensions/hello
```

open it from the launcher by its name. change `main.js`, save, open it again: it always runs what's on disk. mistakes show up right there, with the line number.

or run it in a terminal, which also prints your `console.log` lines:

```bash
/Applications/Potassium.app/Contents/MacOS/Potassium --try "$HOME/Library/Application Support/Potassium/my extensions/hello"
```

add words after the folder to try the search.

## main.js

```js
// a live card: launcher, notch, lock screen
potassium.panel(async ({ settings, storage }) => {
  const reply = await fetch(`https://api.github.com/repos/${settings.repo}`)
  const repo = await reply.json()
  return [{ name: repo.full_name, detail: "stars", value: repo.stargazers_count }]
})

// runs as you type, when it's open in the launcher
potassium.search(async query => [{ name: query.toUpperCase(), copy: query.toUpperCase() }])
```

use one or both. give back a list of rows:

| | |
|---|---|
| `name` | the main text |
| `detail` | smaller text next to it |
| `value` | on the right |
| `part` | 0 to 1, drawn as a little ring |
| `tint` | `"good"`, `"warn"` or `"bad"`, the colour of the value |
| `link` | an https page that opens with return |
| `copy` | what gets copied |

a card shows the first 3 rows. opening it shows up to 50.

`fetch` works like in a browser, with `ok`, `status`, `text()` and `json()`. `storage.set("key", anything)` is remembered until next time. for autocomplete, use [potassium.d.ts](potassium.d.ts).

## extension.json

```json
{
  "id": "github-repo",
  "name": "github repo",
  "about": "stars, forks and issues of one repo",
  "icon": "star",
  "by": "your name",
  "github": "your-github-name",
  "sites": ["api.github.com"],
  "settings": [{ "key": "repo", "name": "repo", "hint": "owner/name", "value": "swiftlang/swift" }],
  "every": 30
}
```

| | |
|---|---|
| `id` | small letters, numbers and dashes. the same as the folder's name |
| `icon` | a name from the list below, or `icon.svg` next to this file. shapes only, one colour: it's drawn in the app's own colour |
| `by` | shown as "developed by …" |
| `github` | optional, makes your name a link |
| `sites` | every site it talks to. nothing else gets through. `[]` if none |
| `search` | optional, what the empty search box says |
| `settings` | optional, up to 4 things to ask for. `value` is what it starts with |
| `every` | optional, minutes until a card is out of date. 15 if you leave it out |

<details>
<summary>icon names</summary>
<br>

`arrow` `back` `bolt` `calc` `calendar` `camera` `chevron` `chip` `clip` `close` `cloud` `coffee` `coin` `copy` `doc` `drop` `eject` `exit` `eye` `folder` `gauge` `gear` `globe` `grid` `hammer` `history` `image` `info` `keyboard` `layers` `layout` `lines` `link` `lock` `lyrics` `menu` `moon` `mouse` `music` `mute` `next` `notch` `off` `open` `play` `plus` `power` `previous` `pulse` `restart` `search` `shield` `shuffle` `smile` `sound` `spark` `star` `sun` `tag` `term` `text` `tick` `timer` `translate` `trash` `tray` `tv` `widgets` `window`
</details>

## what it can't do

each run gets its own small process that macos locks down. it can't read or write files, open apps, or connect to anything itself. potassium fetches pages for it, only over https and only from its `sites`. it's stopped after 15 seconds, 6 seconds of hard thinking or 300 MB.

settings are saved as plain text, so don't ask for passwords or secret keys.

## put it in the store

add your folder to [`store/extensions`](../store) and open a pull request. [here's how](../store/README.md).
