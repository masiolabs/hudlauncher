# Contributing to HUD Launcher

Thanks for your interest in HUD Launcher. Bug reports and ideas are very welcome.

## Reporting a bug

Open an issue using the **Bug report** template:
https://github.com/masiolabs/hudlauncher/issues/new/choose

Please include:

- Your macOS version (Apple menu > About This Mac).
- The HUD Launcher version (select HUD Launcher in the Applications folder and
  choose File > Get Info).
- The steps to reproduce the problem, what you expected, and what happened instead.
- A short excerpt from `~/.hudlauncher.log` around the time of the problem.
  **Remove private data first**: the log can contain the text of your shell
  commands (and any tokens or passwords in them), app names and paths in your
  home folder.

If the problem is with a specific command, the relevant entry from
`~/.hudlauncher.json` helps too, again with anything private removed.

## Requesting a feature

Feature requests are welcome as issues. Use the **Feature request** template and
describe the problem you want to solve, not only the solution you have in mind.

## Pull requests

Pull requests are not accepted for now. HUD Launcher is a small project with a
single maintainer, and reviewing outside code is more than I can take on at the
moment. Please open an issue instead: a clear report or idea is the most helpful
contribution right now. This may change in the future.

## Building from source

You need macOS 14 or later and the Xcode command line tools.

```bash
make build   # compiles the app into bin/HUDLauncher
make run     # builds and runs it from the terminal
make test    # runs the unit tests
```

HUD Launcher needs the **Accessibility** permission
(System Settings > Privacy & Security > Accessibility) to see global hotkeys and
mouse buttons.

## Security issues

Please do not report security issues in public issues. See [SECURITY.md](SECURITY.md)
for how to report them privately.
