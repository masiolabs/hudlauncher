# HUD Launcher Help

HUD Launcher binds things that are hard to remember (apps, key combos, shell commands, window moves) to keys. One key press runs one action. Nothing runs in the background reacting to anything but your press.

## Contents

- [Concepts](#concepts)
- [Getting started](#getting-started)
- [Recipes: everyday pains, solved](#recipes-everyday-pains-solved)
- [Binding a key](#binding-a-key)
- [What can't be bound, and why](#what-cant-be-bound-and-why)
- [Actions](#actions)
- [Window commands](#window-commands)
- [Focus by direction](#focus-by-direction)
- [Move a window to another display](#move-a-window-to-another-display)
- [The service](#the-service)
- [Troubleshooting](#troubleshooting)
- [Safety](#safety)
- [Files](#files)
- [Config format](#config-format)

## Concepts

| Term | What it is |
| --- | --- |
| **Trigger** | A key combo or mouse button that opens the HUD from any app. You can have up to 5. The default is <kbd>⌥S</kbd> (opt+S). |
| **HUD** | The panel the trigger opens. It lists every HUD command with its key, so it doubles as your cheat sheet. |
| **HUD command** | An action with a key that works only while the HUD is open. Because of that, a single letter is fine. |
| **Global key** | An action with a key that works in any app, without opening the HUD. It follows the same rules as triggers. |
| **Section** | The HUD groups commands by action type: Apps, Windows, Shortcuts, Shell. Settings lists them the same way. |

How the HUD works:

- Press a trigger to open the HUD. Press it again, or <kbd>esc</kbd>, or click **esc close** at its bottom right, to close it. A click on another window does not close it: while it is open, the HUD takes your keys.
- Press a command's key, or click its row: the HUD closes and the action runs. Keys and window actions go to the app that was in front before the HUD opened.
- While the HUD is open, it takes every key and mouse button 3 and up. Keys that aren't bound do nothing, and global keys don't fire.

When to use which:

- **HUD command**: things you use now and then and would forget the key for. Two presses (trigger, then letter), nothing to memorize.
- **Global key**: things you use all the time and already know by heart, such as focus moves.

## Getting started

On the first launch a **Welcome** page walks you through it: what HUD Launcher is, the Accessibility permission, a starter set of HUD commands (uncheck what you don't want: a click on its row does it too), and a first press of the trigger. Open it again any time from the menu-bar icon › **Welcome…**.

The starter set, all on apps and keys every Mac has:

| Key in the HUD | Command |
| --- | --- |
| <kbd>F</kbd> <kbd>S</kbd> <kbd>T</kbd> <kbd>,</kbd> | Open Finder, Safari, Terminal, System Settings |
| <kbd>←</kbd> <kbd>→</kbd> <kbd>↑</kbd> <kbd>↓</kbd> | Left, right, top, bottom half of the window |
| <kbd>M</kbd> / <kbd>⇧F</kbd> | Maximize / Full screen |
| <kbd>4</kbd> | Screenshot of an area: presses <kbd>⇧⌘4</kbd> (shift+cmd+4) |

To set things up yourself:

1. Grant Accessibility: System Settings › Privacy & Security › Accessibility, turn HUD Launcher on. Welcome's **Open System Settings** button takes you there, and HUD Launcher is already in the list, switched off. On a later launch without the permission, macOS asks in its own window; its **Open System Settings** button leads to the same place.
2. Open **Settings** from the menu-bar icon.
3. In **HUD commands**, pick the tab of what you want (**Apps**, **Windows**, **Shortcuts** or **Shell**), click its **Add** button under the list, set it up, and record a key.
4. Click **Save** at the bottom left of Settings.
5. Press the trigger, <kbd>⌥S</kbd> (opt+S) by default, and press that key.

Settings has five sections:

| Section | What you set there |
| --- | --- |
| **General** | HUD triggers (up to 5), the binding rules, the Accessibility status. |
| **HUD commands** | Commands shown in the HUD, each with a key that works inside the HUD. |
| **Global keys** | Commands that fire from any app. |
| **Appearance** | HUD theme (Ink, Paper, Mocha, Latte, Cyberpunk, Retro, or your own four colors). Settings and the other windows follow the system's light or dark look. |
| **Help** | This guide. <kbd>⌘F</kbd> (cmd+F) finds text in it. The menu-bar icon › **Help** opens it too. |

Changes take effect when you click **Save** at the bottom left, or press <kbd>⌘S</kbd> (cmd+S); until then the HUD and global keys work as before. **Discard** asks first, then returns everything to the last save (or to the file, if it changed on disk meanwhile), and closing Settings with unsaved changes asks whether to save them. Deleting a command and removing a trigger ask first. If the config file changes on disk while you have unsaved changes, Settings offers **Reload** (take the file, drop your changes) or **Keep mine** (your next Save writes over it). **Reveal config file** shows the config in Finder.

## Recipes: everyday pains, solved

Each recipe is a small macOS annoyance and the two-minute fix. No scripts to write, nothing else to install and learn: you pick an action in Settings and press the key you want. If you can set an alarm on your phone, you can do this.

Every recipe works two ways. As a **HUD command** (Settings › **HUD commands**, the tab of its kind, its **Add** button): press the trigger, then one letter. As a **global key** (Settings › **Global keys**, **+**, the action): one combo from any app. Click **Record** and press your key, then **Save**; see [Binding a key](#binding-a-key).

### Switch to an app in one press

**The pain:** <kbd>⌘Tab</kbd> (cmd+Tab) makes you cycle through every open app, and the Dock makes you reach for the mouse.

**The fix:** an **Open app** command per app you use a lot: <kbd>S</kbd> for Slack, <kbd>B</kbd> for the browser. It opens the app, or brings it forward if it runs.

1. HUD commands › **Apps** › **Add app**, type the app's name and pick it.
2. Record a letter, for example <kbd>S</kbd>.
3. Press the trigger, then <kbd>S</kbd>.

### Show all windows of one app

**The pain:** with three browser windows, or Slack with a huddle running, switching to the app brings forward whatever window macOS picks, and finding the right one means Mission Control or a right-click on the Dock icon.

**The fix:** a **Press keys** command that presses <kbd>⌃↓</kbd> (ctrl+down), macOS's own "Application windows" shortcut. It spreads out the windows of the app in front, and you click the one you need.

1. HUD commands › **Shortcuts** › **Add shortcut**, click **Record** and press <kbd>⌃↓</kbd> (ctrl+down).
2. Record a key for it, for example <kbd>Tab</kbd>.
3. In the app you want, press the trigger, then <kbd>Tab</kbd>.

It needs the "Application windows" shortcut on, as it is out of the box: System Settings › Keyboard › Keyboard Shortcuts › Mission Control.

### Put two windows side by side

**The pain:** macOS tiles windows only by dragging them to a screen edge, or through the Window menu, which some apps don't have.

**The fix:** **Window** commands **Left half** and **Right half**. They work in any app, also on windows that fill the whole screen.

1. HUD commands › **Windows** › **Add window command**, click **Left half**, record <kbd>←</kbd>. Do the same for **Right half** with <kbd>→</kbd>.
2. In one window press the trigger, then <kbd>←</kbd>; in the other, the trigger, then <kbd>→</kbd>.

**Maximize** and **Full screen** work the same way. See [Window commands](#window-commands).

### Jump between windows by direction

**The pain:** with a few windows laid out side by side, <kbd>⌘Tab</kbd> (cmd+Tab) goes by app and by order of use, not by where the windows are.

**The fix:** **Focus left / right / up / down**: focus moves to the nearest window that way, like arrow keys for windows.

1. Global keys › **+** › **Window**, click **Left** under **Move focus to the window on the**, record a combo, for example <kbd>⌃⌘H</kbd> (ctrl+cmd+H).
2. Add **Focus right**, **Focus up** and **Focus down** the same way.

See [Focus by direction](#focus-by-direction).

### Send a window to your other display

**The pain:** dragging a window to another monitor is fiddly, it lands at the wrong size, and it can't be dropped onto a monitor showing an app in full screen.

**The fix:** **To display up / down / left / right**: the window moves to the display that way and takes the same place there, a half stays a half.

1. Global keys › **+** › **Window**, click **Up** (the direction of your other display) under **Send the window to the display on the**, record a combo.
2. Add the way back, for example **To display down**.
3. Put a window on one display and press the combo.

See [Move a window to another display](#move-a-window-to-another-display).

### A shortcut you never remember

**The pain:** macOS hides useful things behind three-key combos: a screenshot of an area is <kbd>⇧⌘4</kbd> (shift+cmd+4), screen recording is <kbd>⇧⌘5</kbd> (shift+cmd+5).

**The fix:** a **Press keys** command with a name you can read. The HUD shows it, so there is nothing to memorize.

1. HUD commands › **Shortcuts** › **Add shortcut**, record <kbd>⇧⌘4</kbd> (shift+cmd+4), name it "Screenshot of an area".
2. Record a letter, for example <kbd>4</kbd>.
3. Press the trigger: the HUD lists it, press <kbd>4</kbd>.

### Run a command without opening Terminal

**The pain:** small things you do in Terminal, like opening a folder or switching dark mode, take a window, typing and remembering the command.

**The fix:** a **Run shell** command. It runs in your usual shell, and **Run now** shows the result right in Settings.

1. HUD commands › **Shell** › **Add shell command**, for example `open ~/Downloads`.
2. Record a letter, press **Run now** to try it.

Only run commands you understand: see [Safety](#safety).

### Play/Pause on a keyboard without media keys

**The pain:** many external keyboards have no media keys.

**The fix:** a **Press keys** command with **Special** › **Play / Pause** (also Next Track, Previous Track, Volume, Mute, Brightness).

1. Global keys › **+** › **Press keys** › **Special** › **Play / Pause**.
2. Record a combo you don't use elsewhere.

## Binding a key

1. Click **Record** in a key field. The field says "Press keys or a mouse button…".
2. Press the key combo or mouse button. While you hold modifiers, the field shows them, for example <kbd>⌃⌥</kbd> (ctrl+opt).
3. The press is recorded and doesn't reach any other app. Even a system shortcut like <kbd>⌘Space</kbd> (cmd+Space) is recorded without opening Spotlight.

Details:

- A refused press shows the reason, and recording goes on: press something else.
- <kbd>esc</kbd> (without modifiers) cancels. Recording stops by itself after 15 seconds.
- While recording, none of your bindings fire.
- A lone right Command or right Option key is recorded when you release it.
- If the combo is already used by another trigger or global key, you get a warning: **Use anyway** moves it here: a trigger that had it is removed, a global key that had it is left with no key. **Cancel** keeps things as they were. HUD commands warn the same way about other HUD commands; Use anyway leaves the other command with no key.

## What can't be bound, and why

### Triggers and global keys

| Allowed | Not allowed |
| --- | --- |
| Anything with <kbd>⌃</kbd>, <kbd>⌥</kbd>, <kbd>⇧</kbd> or <kbd>⌘</kbd> | A letter, digit, Space, Return, Tab, arrow, Home, End, Page Up or Page Down alone: it would be taken from every app, and you could no longer type it. |
| F1–F20 alone | <kbd>esc</kbd>: it cancels recording and closes the HUD. |
| Right <kbd>⌘</kbd> or right <kbd>⌥</kbd> alone (fires on release) | Left <kbd>⌃</kbd>, <kbd>⌥</kbd>, <kbd>⇧</kbd> or <kbd>⌘</kbd> alone: it would fire on every <kbd>⌘C</kbd> or <kbd>⌥</kbd>-letter. Use the right-hand key. |
| A key your keyboard sends that macOS has no name for | Right <kbd>⌘</kbd> or right <kbd>⌥</kbd> together with other modifiers. |
| Mouse buttons 3 and up | Left and right mouse buttons. |
| | Media keys: they can't be listened for. They can only be pressed by a Press keys action. |
| | A sixth trigger: the limit is 5. |

A lone right <kbd>⌘</kbd> or <kbd>⌥</kbd> fires only if nothing else happened while you held it: no other key, click, scroll or modifier. So right <kbd>⌘</kbd> plus <kbd>C</kbd> is still a normal Copy.

A combo bound as a trigger or global key is taken from every app: the app in front never sees it. Pick combos you don't need elsewhere. For example, <kbd>⌘H</kbd> (cmd+H) hides the front app in macOS, so it's a poor choice.

System shortcuts can be bound too, <kbd>⌘Tab</kbd> (cmd+Tab), <kbd>⌥Space</kbd> (opt+Space) or Mission Control's <kbd>⌃↑</kbd> (ctrl+up) included. Binding one takes it away from macOS while HUD Launcher runs: the press does your action instead, and the system shortcut stops working until you remove the binding or quit HUD Launcher.

### HUD command keys

Any key or mouse button 3 and up, a single letter included, except:

- <kbd>esc</kbd> (it closes the HUD),
- a key that is also a HUD trigger (inside the HUD, a trigger closes it),
- a modifier alone,
- left and right mouse buttons, and media keys.

### In a config edited by hand

A binding that breaks these rules, or a second binding of the same combo, is not armed: the first one wins. Settings shows it in red under the key, **Not active:** with the reason (only the binding that is not armed is marked, never the one that wins), and the reason is also written to the log. Triggers and global keys share one pool of combos; HUD commands have their own.

## Actions

Each HUD command and global key has one action, chosen when you add it: in **HUD commands** by the tab you add it in (Apps, Windows, Shortcuts, Shell), in **Global keys** from the **+** menu. It does not change later: to make it another kind, delete it and add a new one.

| Action | What it does | Example |
| --- | --- | --- |
| **Open app** | Opens the app, or brings it forward if it's running. | Safari |
| **Press keys** | Presses one key combo, as if you typed it. | <kbd>⇧⌘4</kbd> (screenshot of an area) |
| **Run shell** | Runs a command in your shell, with your login shell's environment. | `open ~/Downloads` |
| **Window** | Moves or focuses a window. | Left half, Focus right, To display up |

### Open app

- Type an app name and pick from the installed apps, or click **Choose…** to browse. The name in the HUD and the icon fill in by themselves.
- You can also enter a full path to an `.app`, or a bundle identifier such as `com.apple.Safari`. If the bundle identifier belongs to an installed app, Settings shows that app's icon and path.
- If no installed app matches the name, HUD Launcher falls back to `open -a <name>`.
- A command-line program (for example `/usr/local/bin/mytool`) is not an app. Settings says so and offers **Move to Shell**, which makes it a shell command with the same name and key.

### Press keys

- Record the combo by pressing it. Anything is allowed here, even a single letter or <kbd>esc</kbd>: this is what gets pressed, not what is listened for.
- Keys you can't press while recording come from the **Special** menu: <kbd>esc</kbd>, <kbd>⌘Tab</kbd> (cmd+Tab), <kbd>⌘Space</kbd> (cmd+Space), Volume Up/Down, Mute, Play/Pause, Next Track, Previous Track, Brightness Up/Down.
- From the HUD, the keys go to the app that was in front before the HUD opened.
- One action presses one combo. It can't type text or play a sequence.
- Mouse buttons and lone modifiers can't be pressed.

Use it to make an awkward shortcut cheap: bind <kbd>⌃⇧⌘4</kbd> (ctrl+shift+cmd+4), which copies a screenshot of an area to the clipboard, to <kbd>4</kbd> in the HUD, and it stays listed there for when you forget it.

### Run shell

- The command runs in your shell with the environment your login shell sets up (`PATH` and other variables), so tools from Homebrew or `~/.local/bin` are found even when HUD Launcher was started at login. Aliases and shell functions from your startup files are not available; use the full command.
- A command can span several lines.
- The command gets no input (stdin is empty), and its output is not shown anywhere except the last-run box.
- **Run now** runs it from Settings. The **Last run** box shows the exit code, time, duration and the end of the error output (or of the output, if there's no error). It keeps the last run of each command until HUD Launcher quits, whether it ran from the HUD, a global key or Run now.

Examples:

```sh
open -a "Visual Studio Code" ~/projects/notes
```

```sh
osascript -e 'tell application "Music" to playpause'
```

### Window

Settings shows every window command as a picture: click the one you want. See [Window commands](#window-commands), [Focus by direction](#focus-by-direction) and [Move a window to another display](#move-a-window-to-another-display).

## Window commands

A Window action works on any app's window, whatever its size, even where macOS's own tiling doesn't.

| Command | What it does |
| --- | --- |
| **Left half**, **Right half**, **Top half**, **Bottom half** | Fills that half of the screen, edge to edge (the visible part, without a shown menu bar or Dock). |
| **Maximize** | Fills the screen edge to edge. Run it again to put the window back where it was. |
| **Full screen** | Native full screen, like the green button. Run it again to leave. |

- From the HUD, the command acts on the window that was in front before the HUD opened. From a global key, on the window in front.
- A window in full screen leaves it first, then the half or Maximize is applied.
- Maximize remembers each window's old place only while HUD Launcher runs. After a restart, Maximize on a window that is already maximized leaves it as it is.

Suggested setup, as HUD commands (the arrow keys are fine inside the HUD):

| Key in the HUD | Command |
| --- | --- |
| <kbd>←</kbd> | Left half |
| <kbd>→</kbd> | Right half |
| <kbd>↑</kbd> | Top half |
| <kbd>↓</kbd> | Bottom half |
| <kbd>M</kbd> | Maximize |
| <kbd>⇧F</kbd> | Full screen |

## Focus by direction

**Focus left**, **Focus right**, **Focus up** and **Focus down** move keyboard focus to the neighboring window that way.

- Only windows you can see take part. Minimized and hidden windows, windows on other desktops, and windows whose center is covered by another window are skipped.
- The nearest window straight that way wins: one sharing your window's row (for left and right) or column (for up and down).
- If none lies straight that way, the nearest one diagonally that way is picked, but only among windows past your window's edge.
- If no window lies that way, nothing happens. Focus doesn't wrap around to the other side.
- Only the chosen window comes forward; the app's other windows stay where they are.
- Two windows of the same app work like any others.

Suggested global keys:

| Key | Command |
| --- | --- |
| <kbd>⌃⌘H</kbd> | Focus left |
| <kbd>⌃⌘J</kbd> | Focus down |
| <kbd>⌃⌘K</kbd> | Focus up |
| <kbd>⌃⌘L</kbd> | Focus right |

Plain <kbd>⌘</kbd> or <kbd>⌥⌘</kbd> (opt+cmd) with H, J, K or L collides with macOS and app shortcuts: <kbd>⌘H</kbd> (cmd+H) hides the app, <kbd>⌥⌘H</kbd> (opt+cmd+H) hides the others.

## Move a window to another display

With more than one display, **To display left**, **To display right**, **To display up** and **To display down** move the window to the neighboring display that way.

- "That way" follows how the displays are arranged in System Settings › Displays. If your monitor stands above your laptop, it's **To display up** from the laptop and **To display down** back.
- The window keeps its place on the screen: a left half stays a left half, a maximized window stays maximized, and a smaller window keeps its position and size in proportion to the new display.
- A window in full screen leaves full screen, moves, and goes full screen on the other display. You'll see two animations, about two seconds in all.
- If no display lies that way, nothing happens. It doesn't wrap around.
- If two displays lie that way, the one nearer the window is picked.
- An app that won't make its window small enough still gets the window wholly onto the new display.
- Windows can't be moved to another desktop (Space): macOS has no public way to do it.

These commands have no keys out of the box: see the recipe [Send a window to your other display](#send-a-window-to-your-other-display).

## The service

Watching keys and mouse buttons is a service you can stop without quitting. It starts every time HUD Launcher launches.

The menu-bar menu has:

| Item | What it does |
| --- | --- |
| Status line | Shown only when something is wrong (see below). |
| **Open Permission Settings** | Shown only when the Accessibility permission is missing. |
| **Settings…** <kbd>⌘,</kbd> | Opens Settings. |
| **Help** | Opens this guide in Settings. |
| **Welcome…** | Opens the Welcome page again. |
| **About HUD Launcher** | Version, links and **Copy version info** for bug reports. |
| **Buy us a coffee** | Opens our Ko-fi page in your browser. |
| **Open Log** | Opens `~/.hudlauncher.log`. |
| **Stop Service** / **Start Service** | Turns the service off and on. |
| **Quit** | Quits HUD Launcher. |

While the service is stopped:

- No trigger, HUD key or global key fires; every key and click reaches other apps untouched.
- An open HUD closes, and the menu-bar icon looks dimmed.
- It stays stopped until you start it, even if the permission changes.

If the Accessibility permission is removed while HUD Launcher runs:

- The service stops at once, so your keyboard and mouse keep working without a pause.
- The menu says **Stopped: no Accessibility permission** and offers **Open Permission Settings**.
- When you grant the permission again, the service starts by itself. No restart needed.

Status lines you may see:

| Status | Meaning |
| --- | --- |
| Service stopped: hotkeys are off | You stopped it. Pick **Start Service**. |
| Stopped: no Accessibility permission | Grant the permission; the service starts by itself. |
| Secure Input on – likely *app*: keyboard trigger blocked | See [Secure Input](#keyboard-triggers-stopped-working-but-the-mouse-trigger-works). |
| Paused: macOS kept disabling the event tap, retrying soon | macOS disabled HUD Launcher's key watcher more than 3 times in a minute. It pauses for 30 seconds, then starts again. |
| Event tap inactive, recovering… | Usually clears by itself. |

## Troubleshooting

Reporting a problem? The menu-bar icon › **About HUD Launcher** › **Copy version info** copies the app and macOS versions for your report.

### Nothing happens when I press the trigger

1. Check the menu-bar menu for a status line.
2. Open **Settings › General**. It should say **Accessibility is allowed**. If it says **Accessibility is not allowed**, click **Open System Settings** and turn HUD Launcher on.
3. **The permission is on, but nothing works.** macOS can keep an old grant that no longer matches the app, for example after an update or reinstall. In System Settings › Privacy & Security › Accessibility, select HUD Launcher, remove it with **−**, then add it again with **+**. Turning the switch off and on is not enough.
4. Check that the trigger is what you think in **Settings › General**. The default is <kbd>⌥S</kbd> (opt+S).
5. If you edited the config by hand, look in Settings for a key marked **Not active:** in red, with the reason (the log has it too).

### Keyboard triggers stopped working, but the mouse trigger works

Some app turned on **Secure Keyboard Input**, and macOS hides keystrokes from HUD Launcher. Nothing can bypass this, by design. The menu shows a warning with the likely app, and when you click Record in Settings, it says which app holds Secure Input.

- Usual causes: a focused password field, or a password manager with a locked database or an open unlock prompt, even in the background (KeePassXC does this, for example after it locks itself when you are inactive).
- Fix: unlock the app, close its password prompt, or quit it.
- Meanwhile, mouse triggers and global keys on mouse buttons still work, and keys inside an already open HUD still work. Global keys on the keyboard do not fire until Secure Input is released.

### Settings says entries could not be read

The orange banner at the top of Settings means part of `~/.hudlauncher.json` could not be read, for example "1 entry in the config could not be read and was skipped." Hover over it to see each problem.

- Only the broken entries are skipped; everything else loads.
- A theme color that isn't a 6-digit hex color is replaced by the default and marked in **Appearance**.
- A command whose `type` this version doesn't know (written by a newer version, or by hand) is kept in the file as it is, but its key does nothing. The banner counts such entries; Settings shows them read only, with Delete.
- If the whole file isn't valid JSON, nothing in it is used. The banner says so, with the line of the error when it is known; hover over it to see the JSON error. Fix the file; your next save in Settings replaces it with the config in use (the broken file is kept as a backup). At launch, HUD Launcher then starts with the defaults: the trigger <kbd>⌥S</kbd> (opt+S) and no commands. If the file breaks while HUD Launcher runs, it keeps using the config it read last.
- Before Settings first saves over a file with problems, HUD Launcher copies it to `~/.hudlauncher.json.bak`. Your original is kept there; it is written once, before the first save only.
- Click **Reveal config file** to open the file in Finder and fix it.

### Keys and clicks are stuck

Quit HUD Launcher from Terminal (or over ssh from another machine):

```sh
osascript -e 'quit app "HUD Launcher"'
```

or `pkill -x HUDLauncher`. Input comes back as soon as the process is gone.

### A shell command doesn't work

- Click **Run now** in its editor and read the **Last run** box: the exit code and the end of the error output.
- Exit code 127 means the command was not found. Check that it runs in a new Terminal window.

## Safety

**Shell actions run with HUD Launcher's own rights, including its Accessibility permission.** A command in your config can do anything you can do, and can also watch and send keys and control other apps' windows without asking.

- Only use configs you wrote yourself or fully trust.
- Read every Run shell command before you import someone else's config.
- Don't put passwords or tokens in commands. Keep secrets in your keychain or in files only you can read, and have the command read them from there.

The config is read again every time you open the HUD, so a changed file takes effect the next time you open it.


## Files

| File | What it is |
| --- | --- |
| `~/.hudlauncher.json` | Your config: triggers, HUD commands, global keys, theme. Plain JSON you can copy to another Mac. |
| `~/.hudlauncher.json.bak` | A copy of a config with problems, made before Settings first saved over it. |
| `~/.hudlauncher.log` | The log. It records matched bindings and service events, never your keystrokes and never shell command text. When it reaches 1 MB, it is renamed to `~/.hudlauncher.log.1` and a new one starts. |

All files are local and readable only by your user account.

Without a config file (the first launch), HUD Launcher writes a new one with the trigger <kbd>⌥S</kbd> (opt+S) and a starter set of commands, and opens the Welcome window. Uncheck a starter command in Welcome to remove it.

You can edit the file by hand, but a save from Settings keeps only the fields HUD Launcher knows: anything you add yourself (a note, your own key) is dropped then. Changes are picked up the next time you open the HUD or Settings, and within about a second while Settings is open. Until then, the old triggers and global keys stay in effect: to try a new trigger, open the HUD once with an old one, or open Settings.

## Config format

```json
{
  "global": {
    "triggers": ["opt+s", "btn4"],
    "theme": { "base": "#1c1a2b", "mauve": "#9a98b5", "green": "#9be7b0", "text": "#ececf2" }
  },
  "items": [
    { "key": "t", "label": "Terminal", "type": "app", "value": "Terminal" },
    { "key": "left", "label": "Left half", "type": "window", "value": "left" },
    { "key": "4", "label": "Screenshot area", "type": "keys", "value": "cmd+shift+4" },
    { "key": "d", "label": "Downloads", "type": "shell", "value": "open ~/Downloads" }
  ],
  "globalCommands": [
    { "trigger": "ctrl+cmd+h", "label": "Focus left", "type": "window", "value": "focus-left" },
    { "trigger": "f13", "label": "Play/Pause", "type": "keys", "value": "playpause" }
  ]
}
```

| Field | Values |
| --- | --- |
| `type` | `app`, `keys`, `shell`, `window` |
| `value` for `window` | `left`, `right`, `top`, `bottom`, `maximize`, `fullscreen`, `focus-left`, `focus-right`, `focus-up`, `focus-down`, `display-left`, `display-right`, `display-up`, `display-down` |
| `value` for `keys` (media) | `volumeup`, `volumedown`, `mute`, `playpause`, `nexttrack`, `prevtrack`, `brightnessup`, `brightnessdown` |
| Theme colors | `base` (background), `green` (keys), `text` (names), `mauve` (labels: section names and the footer); each `#RRGGBB`. Without a theme the HUD uses Ink. |

Writing keys:

- A key means its place on a US keyboard, whatever layout you type in: `s` is the key where a US keyboard has S, so your bindings keep working when you switch to another layout.
- Modifiers and the key are joined with `+`, in any order and any case: `ctrl`, `opt`, `shift`, `cmd`, `fn` (also `control`, `ctl`, `option`, `alt`, `command`, `function`, `globe`).
- Keys: letters and digits, `space`, `return` (or `enter`), `tab`, `esc` (or `escape`), `backspace`, `delete` (forward delete; or `forwarddelete`), `left`, `right`, `up`, `down`, `home`, `end`, `pageup` (`pgup`), `pagedown` (`pgdn`, `pgdown`), `f1`–`f20`, keypad keys as `kp0`–`kp9`.
- Mouse buttons: `btn3`, `btn4`, and up.
- Lone right modifiers: `rcmd`, `ropt`.
- A key macOS has no name for: `key` plus its key code, such as `key110`.

The easiest way to get a key right is to record it in Settings and look at the file.
