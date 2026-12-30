# before the first release

- [ ] make github.com/vqol/potassium public, without `potassium-handoff/` (it's in `.gitignore`).

# each release

1. change `VERSION`
2. run `scripts/test.sh`, then `./install.sh --here` and try it
3. push, then make a github release with a tag like `v0.1.0`. `install.sh` and the update check both read the latest release.
4. the windows build is added to the same release a few minutes later, by the second job in `release.yml`. if that job fails the mac release is still fine, and `install.ps1` keeps giving people the last one that has a windows zip
