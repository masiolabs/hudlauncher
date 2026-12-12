# HUD Launcher

A small macOS menu-bar launcher: bind apps, shell commands, key combos and window moves to keys, and see them all on one cheat sheet when you need it.

![The HUD: every command you bound, each with its key](images/hud.png)

## Why

HUD Launcher was made by a Linux user who moved to a Mac and missed the tiling-window-manager habit: one key press does one thing, right away.

It is not a tiling window manager. Nothing runs in the background reacting to windows or apps; HUD Launcher acts only when you press one of your keys.

It does three jobs, each with one key press:

- **Put windows in order**: move the front window to a half, maximize it, send it to the display next to it, or move focus to the window next to it.
- **Switch to the app you need**: one key opens it or brings it forward.
- **Run a key combo cheaply**: press a hard-to-remember shortcut, a media key, or a shell command.

And you don't have to memorize any of it. Press the trigger and the HUD shows everything you have bound, each with its key. Look, then press the key.

Inspired by [tmux](https://github.com/tmux/tmux) (a prefix key, then one key for the action) and [skhd](https://github.com/koekeishiya/skhd) (global hotkeys that run anything).

## Features

- **HUD**: a trigger (a key combo or a mouse button 3 and up) opens a panel with your commands, grouped as Apps, Windows, Shortcuts and Shell. Press a command's key to run it. Press the trigger again or Esc to close the panel.
- **Global keys**: bind a command to a key that works in any app, without the HUD.
- **Actions**:
  - Open an app.
  - Press keys, including media keys (volume, mute, play/pause, next and previous track, brightness).
  - Run a shell command with your login shell's environment, so tools installed with Homebrew are found.
  - Move the front window, in any app: left, right, top or bottom half, Maximize (press again to restore), native Full screen.
  - Move the front window to the display on its left, right, above or below.
  - Move focus to the neighboring window left, right, up or down, vim-style.
- **Settings window**: record a key by pressing it; changes take effect when you press Save (Discard drops them); each shell command shows its last result.
- **Up to 5 HUD triggers**: key combos, function keys, mouse buttons, or a lone right Command or right Option key.
- **Themes**: six HUD presets (Ink, Paper, Mocha, Latte, Cyberpunk, Retro) or your own colors; the windows follow the system's light or dark look.
- **Portable config**: everything lives in one JSON dotfile, `~/.hudlauncher.json`, that you can copy to another Mac. An entry that can't be read is skipped; the rest still loads.

<p>
  <img src="images/settings.png" alt="Settings: an app bound to a key in the HUD" width="49%">
  <img src="images/appearance.png" alt="Settings: HUD themes and a live preview" width="49%">
</p>

## Install

Requires macOS 14 Sonoma or later, on Apple silicon or Intel.

**Homebrew**

```bash
brew install --cask masiolabs/tap/hudlauncher
```

**DMG**

Download [HUDLauncher.dmg](https://github.com/masiolabs/hudlauncher/releases/latest/download/HUDLauncher.dmg) from the latest release, open it, and drag HUD Launcher to Applications.

## First steps

1. **Launch HUD Launcher.** Its icon appears in the menu bar and the Welcome window opens.
2. **Allow Accessibility.** In Welcome, click **Open System Settings** and turn HUD Launcher on in Privacy & Security › Accessibility. Until you do, HUD Launcher waits and your keyboard and mouse work as usual; it starts by itself once the permission is granted.
3. **Look at your HUD.** Welcome shows a starter set on apps and keys every Mac has. Uncheck what you don't want.
4. **Press the trigger**, `opt+S` (⌥S), in any app. The HUD opens; press a letter to run a command, or Esc to close it.
5. **Make it yours.** Open **Settings** from the menu-bar icon.
   - In **HUD commands**, on the **Apps** tab, click **Add app**, choose an app, and record a single letter as its key.
   - In **Global keys**, click `+`, choose the **Window** action with **Left half**, and record `ctrl+cmd+H` as its key.
   - Click **Save** at the bottom left.

Welcome can be reopened from the menu-bar icon › **Welcome…**. The full manual is in Settings › **Help**, and in [help.md](Resources/help.md).

## Privacy

HUD Launcher has to see every key and mouse button to recognize your triggers. Here is what it does with them:

- **It never logs or stores your keystrokes.** Each key is checked against your bindings in memory and then dropped. Keys that aren't bound pass through to the app in front untouched.
- **The log records only matched bindings**: which trigger or command fired and what kind of action ran, plus service events (started, stopped, permission lost). It never records the text of your shell commands or their output.
- **Everything stays on your Mac.** The config (`~/.hudlauncher.json`) and the log (`~/.hudlauncher.log`) are local files readable only by your user account. HUD Launcher contains no network code: no telemetry, no update checks.
- **Secure Input is respected.** When a password field or a locked password manager turns on Secure Keyboard Input, macOS hides keystrokes from HUD Launcher, and HUD Launcher does not try to get around it.

Shell commands in a config run with HUD Launcher's rights, including its Accessibility permission. Use only configs you wrote or trust.

## Building from source

You need Xcode or the Xcode Command Line Tools with Swift 6 or later: `make build` compiles the sources with `swiftc` directly, and `make test` runs `swift test`, whose tests use Swift Testing.

```bash
make build   # compiles bin/HUDLauncher
make test    # runs the unit tests
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). To report a vulnerability, see [SECURITY.md](SECURITY.md). Release notes are in [CHANGELOG.md](CHANGELOG.md).

## Support

HUD Launcher is free. If it saves you time, you can [buy us a coffee](https://ko-fi.com/masiolabs).

## License

MIT. See [LICENSE](LICENSE).

Mac and macOS are trademarks of Apple Inc., registered in the U.S. and other countries and regions. HUD Launcher is not affiliated with Apple Inc.
