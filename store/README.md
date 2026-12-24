# the store

everything here shows up in potassium, under `store` in the launcher and in settings. each entry is a small json file. to add yours, open a pull request with it.

## add a theme

make one file, `store/themes/your-theme.json`:

```json
{
  "id": "your-theme",
  "name": "your theme",
  "by": "your name",
  "github": "your-github-name",
  "window": "#081418",
  "setup": "#061013",
  "tile": "#1d3a42",
  "accent": "#7fd6e6"
}
```

`window` is the background, `setup` is the background of the setup window, `tile` is behind icons, and `accent` is for switches and buttons. text is white, so keep the first three dark.

## add an extension

make one folder, `store/extensions/your-extension/`, with an `extension.json` and a `main.js`. [the sdk](../sdk) explains both.

## before you send it

```bash
scripts/store.py --check
```

it says what's wrong, in words. github runs the same check on your pull request.

leave `index.json` alone. it's put together by itself once your entry is in.

## what gets in

- it does what it says, and people can read the code
- `sites` only lists what it needs
- no ads, no tracking, and nothing that collects what people type
- your own work, or something you're allowed to share. everything here is [gpl 3](../LICENSE), like the app
