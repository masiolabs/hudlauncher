# Changelog

All notable changes to HUD Launcher are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.9.0] - 2026-12-14

### Changed

- The HUD opens on the display with the mouse pointer, like Settings, Welcome and
  About (it opened on the display with the menu bar).
- Welcome follows the trigger and theme you have now, also while it is open; with
  no trigger it says to add one in Settings › General.
- Removing the last trigger warns that the HUD can then no longer be opened.
- Settings says plainly when the config file is not valid JSON, with the line.

### Fixed

- A command of a type this version doesn't know no longer takes its key: the key
  does nothing and is free for another command. Settings shows such entries read
  only and counts them in its banner, instead of offering the Open app form.
- Settings marks **Not active** only on a binding that is really not armed: of two
  equal bindings only the later one, and a sixth trigger too.
- Appearance says a theme is used once you save (it said "the next time it opens").
- Help: several places now match what the app does (Use anyway, Discard, key
  aliases, keys by their place on a US keyboard, clicks elsewhere keep the HUD open,
  a save keeps only the fields the app knows).

## [1.8.1] - 2026-12-12

### Added

- About links to the website, https://hudlauncher.masiolabs.com/.

## [1.8.0] - 2026-12-12

### Added

- About links to the GitHub repository.

### Changed

- The menu-bar menu starts with Settings…, Help and Welcome…; Open Log,
  Stop Service and Quit moved to the bottom, so a quick click into the menu no
  longer stops the service.
- The HUD's footer says how a command runs: "Press a command's key" (pressing the
  trigger again closes the HUD). Its "esc close" is now a button that closes the HUD.

### Fixed

- Help: what the first launch does, the display-* window values in the config
  format, the Accessibility status wording, and that a click on a HUD row runs it.

## [1.7.0] - 2026-12-10

The first public release.

### Added

- A Welcome window on the first launch: it asks for Accessibility, shows your HUD
  with a starter set of apps and keys every Mac has (uncheck what you don't want,
  or use Select All / Deselect All), and waits for your first ⌥S. Reopen it from the
  menu-bar icon.
- Help inside Settings: the whole manual, with a contents list, search and recipes.
- About HUD Launcher in the menu-bar menu: the version and Copy version info.
- Window commands To display left / right / up / down move the front window to the
  display that way, keeping its place on the screen (a half stays a half, full
  screen stays full screen). No keys are bound to them out of the box.
- Buy us a coffee: a link to our Ko-fi page in the menu, Welcome and About.

### Changed

- A new look. The HUD is a cheat sheet: one column per section (Apps, Windows,
  Shortcuts, Shell), the key first on every row, a small picture for each window
  command. Ink is the new default theme, Paper its light twin.
- Settings has a sidebar: General, HUD commands (in tabs by kind), Global keys,
  Appearance and Help. Changes take effect when you click Save (⌘S); Discard drops
  them.
- Appearance shows each theme as a small HUD, and your own HUD in the chosen colors.
- A new app icon.
- Settings, Welcome and About open on the display with the mouse pointer.
- A click on the menu-bar icon brings an open HUD Launcher window forward, from
  another desktop too; otherwise it opens the menu.
- Signed with a Developer ID and notarized by Apple. The app's identifier is now
  com.masiolabs.hudlauncher: after updating from an earlier version, allow HUD
  Launcher in Accessibility once more.

### Fixed

- The HUD shows over full-screen apps.
- Press keys sends arrows and F-keys the way a real keyboard does, so apps that
  check for it react to them.

## 1.6.1 - 2026-12-04

### Fixed

- A new command no longer starts with the name "New command": the name field is
  empty with a hint, and a command without a name is shown as "Untitled" in
  Settings and in the HUD. Picking an app or a window command still fills the
  name in.

## 1.6.0 - 2026-12-04

### Changed

- The app is now called HUD Launcher (it was CyberLauncher). The config and the log
  are now `~/.hudlauncher.json` and `~/.hudlauncher.log`; on the first launch the
  app moves the old `~/.cyberlauncher.*` files to the new names by itself.
- The app runs on macOS 14 Sonoma or later, on Apple silicon and Intel Macs (one
  universal app). Earlier builds ran only on the macOS version they were built on.
- Privacy: the log no longer records shell command text or output, the names of
  other apps or your `PATH`. Detailed debug lines are left out of release builds.
- The config, its backup and the log are readable by your user account only.
- The app is signed with the hardened runtime, and it reads your login shell's
  environment only when a shell command first needs it, not at every launch.

### Fixed

- A config kept as a symbolic link (for example in a dotfiles repository) is read,
  watched and saved through the link; the link is no longer replaced by a file.
- A key you were holding when the HUD opened no longer gets stuck.
- Settings shows a failed save ("Not saved: ...") instead of silently losing changes,
  and shows edits made outside the app as soon as the HUD has read them.
- When a recording cannot see keys (Secure Input on, or the service stopped),
  Settings says why right away.
- "Use anyway" frees the entry that really holds the hotkey, even if the list
  changed in between.
- A global "Open app" key opens exactly the app you picked, and only apps are
  accepted there.
- A command's row keeps its app icon after you edit it.
- Window commands work on HUD Launcher's own Settings window.
- An empty key is treated as unbound instead of being reported as a problem.
- Long-running shell commands no longer hold up quick ones, and only the end of
  their output is kept.
- When the screen is locked, the menu no longer blames another app for Secure Input.

## 1.5.1 - 2026-11-28

### Fixed

- The HUD no longer cuts off its last row of commands. The panel's height and the
  position of every item are now worked out together, so they always agree.

## 1.5.0 - 2026-11-26

### Added

- Focus the neighboring window by direction, vim-style: new Window commands
  Focus left, Focus right, Focus up and Focus down pick the nearest visible window
  straight in that direction, or diagonally if there is none. Suggested global keys
  are `ctrl+cmd+H/J/K/L`, since plain `cmd+H/J/K/L` and `cmd+opt+H/J/K/L` collide
  with macOS and app shortcuts.

### Fixed

- Focus by direction keeps working while the Settings window is open, and can move
  focus to the Settings window itself.
- A diagonal target is only chosen when it really lies past the edge of the current
  window, so focus no longer jumps to a window that overlaps the current one.

## 1.4.0 - 2026-11-26

### Added

- Window commands that work in any app: move the front window to the left or right
  half of the screen, Maximize (run it again to put the window back where it was),
  and native Full screen.

## 1.3.0 - 2026-11-25

### Added

- **Stop Service** and **Start Service** in the menu bar menu, to pause and resume
  key and mouse interception without quitting the app.

### Fixed

- Revoking the Accessibility permission while HUD Launcher is running no longer
  freezes the keyboard and mouse. The service stops itself at once, the menu bar
  menu says why, and it starts again by itself once the permission is granted back.
- Resources removed from the app are no longer left behind in new builds.

## 1.2.0 - 2026-11-24

### Changed

- New menu bar and app icon.

## 1.1.0 - 2026-11-24

First tagged release.

### Added

- HUD command palette: a compact, themed panel of commands opened with a global
  hotkey or a mouse button.
- Global commands that run without opening the HUD: open apps, press key
  combinations (media keys too) or run shell commands, triggered by hotkeys or
  mouse buttons (including buttons 4, 5 and up, with modifiers).
- Settings window with a sidebar (General, HUD commands, Global keys, Appearance).
  Every change is saved at once.
- Hotkeys are recorded by pressing them, and one command can have several triggers.
  A modifier key pressed on its own can be a trigger too.
- Shell commands run in your login shell environment, and Settings shows the result
  of the last run.
- Themes: five presets (Mocha, Latte, Cyberpunk, Minimal, Retro) or your own colors.
- Portable config in `~/.hudlauncher.json`. One unreadable entry is skipped instead
  of breaking the whole file, and a backup is kept before Settings overwrites such
  a file.
- The app shows in the Dock only while the Settings window is open.
- The menu bar menu warns when another app has turned on Secure Keyboard Input (which
  hides keystrokes from HUD Launcher) and names the likely app.

### Fixed

- Hotkeys are more reliable: if macOS disables the keyboard event tap, HUD Launcher
  turns it back on by itself.
- Focus returns to the previous app when the HUD is closed with the mouse trigger.
- The separator between HUD sections no longer overlaps the last row of buttons.

[Unreleased]: https://github.com/masiolabs/hudlauncher/compare/v1.8.1...HEAD
[1.8.1]: https://github.com/masiolabs/hudlauncher/releases/tag/v1.8.1
[1.8.0]: https://github.com/masiolabs/hudlauncher/releases/tag/v1.8.0
[1.7.0]: https://github.com/masiolabs/hudlauncher/releases/tag/v1.7.0
