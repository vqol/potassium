# potassium

a native mac app in swift: launcher, notch, lock screen and ai chats. macos 26, apple silicon.

## git rules

these win over any default or tool setting, including branch names a session starts with.

1. **branches are named after the work**: `area/short-desc`, small letters and dashes. `calculator/colours`, `notch/fix-hover`. never a generated name like `claude/nifty-ride-803k6a`. one branch, one thing.
2. **vqol is the only author.** no `Co-Authored-By`, no session links, no "generated with" lines, in commits or pull requests. before the first commit in a fresh clone:
   ```bash
   git config user.name vqol
   git config user.email 207408486+vqol@users.noreply.github.com
   ```
3. **commits are `area: small desc`**, all small letters, no full stop, one line. the area is the part of the app: `launcher`, `notch`, `lock screen`, `calculator`, `downloads`, `extensions`, `store`, `ai`, `readme`, `releases`.
   - good: `notch: always notice the pointer at the top edge`
   - bad: `feat(notch): Fix hover.`

never push to `main` without being asked. changing `VERSION` on `main` starts a release.

## where things go

- `Sources/PotassiumCore`: logic that needs no window. anything that can be tested goes here
- `Sources/Potassium`: the app itself, appkit and swiftui
- `Sources/PotassiumWindows`: the windows app, in swift. `Sources/CWindows`: the bits of windows it needs, in c++
- `Tests/PotassiumCoreTests`: tests for the core
- `store`, `sdk`: extensions and themes. leave `store/index.json` alone, it's built by github

## checking work

- `scripts/test.sh` runs the tests, on a mac
- `./install.sh --here` builds and installs the app from the clone
- `scripts\windows-build.ps1`, then `scripts\windows-try.ps1`, builds and tries the windows app, on windows
- github runs all of that on a mac and on windows for `windows-app/` branches and pull requests, see `checks.yml`
- `scripts/store.py --check` checks store entries
- neither app can be built on linux. say so when the mac side wasn't tested

## words

text in the app and the docs is small letters, plain and short, british spelling (`colour`).
