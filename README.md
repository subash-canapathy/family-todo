# Family ToDo

A Microsoft To Do replacement for macOS, Windows and Android. Sign in with a Microsoft or Google
account; your tasks live in your own OneDrive or Google Drive; share lists with your family.

**Status:** planning. See [`docs/gates.md`](docs/gates.md) for the current approval gate and
[`PLAN.md`](PLAN.md) for the product and factory spec.

## Contributing
This repo is built with a Claude Code "software factory". Clone it, run `scripts/init.sh`
(or `scripts/init.ps1`), start `claude`, and follow [`PLAN.md`](PLAN.md) Part A.
Every change is a PR reviewed by CI and a Claude review bot, and merged by the owner.

**Windows:** install [Git for Windows](https://git-scm.com/downloads/win) (it provides Git Bash),
Node.js and Python 3 from python.org or winget (the Microsoft Store `python3` alias does not count). Claude Code runs this
repo's hooks with Git Bash; `scripts/init.ps1` checks all of this and runs `scripts/test-hooks.sh`.
If Claude Code can't find Git Bash, set `CLAUDE_CODE_GIT_BASH_PATH` to its `bash.exe`. Without it,
the push-to-main guard hook blocks every command rather than letting them through.
