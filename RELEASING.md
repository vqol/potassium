# before the first release

- [ ] make github.com/vqol/potassium public, without `potassium-handoff/` (it's in `.gitignore`).

# each release

1. change `VERSION`
2. run `scripts/test.sh`, then `./install.sh --here` and try it
3. push, then make a github release with a tag like `v0.1.0`. `install.sh` and the update check both read the latest release.
