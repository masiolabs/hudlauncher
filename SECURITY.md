# Security Policy

## Supported versions

Only the latest release of HUD Launcher gets security fixes. Please update
before reporting a problem.

## Reporting a vulnerability

Please report security issues privately, not in public issues:

- Use GitHub's private vulnerability reporting on this repository:
  [Security tab > Report a vulnerability](https://github.com/masiolabs/hudlauncher/security/advisories/new).
  Only the maintainers see the report.

Include the HUD Launcher and macOS versions, what an attacker could do, and the
steps to reproduce. You will get a reply as soon as possible. Please give us a
reasonable time to release a fix before disclosing the issue publicly.

## What HUD Launcher can do on your Mac

HUD Launcher needs the **Accessibility** permission. With it, the app can:

- see every key press and mouse click system-wide, so it can react to your
  hotkeys and mouse buttons;
- post key presses to other apps (for "keys" actions);
- move, resize and focus windows of other apps (for Window commands).

HUD Launcher does not record or store what you type. Keys that are not bound
to a command pass through untouched and are not logged. The app makes no network
connections of its own.

### Shell actions run with the app's rights

Shell commands in your config run in your login shell, as your user, started by
HUD Launcher. They may also benefit from HUD Launcher's Accessibility
permission. In practice, anything in `~/.hudlauncher.json` can do anything you
can do.

**Never import a config from someone you do not trust**, and read every shell
command in a shared config before you use it.

### What ends up in the log

`~/.hudlauncher.log` (and the rotated `~/.hudlauncher.log.1`) is meant for
troubleshooting and readable only by your user account, like the config. It
records which binding fired and the label and kind of the action that ran (for
example `Action shell: Backup notes`), the exit code of a failed shell command,
service and permission events, and problems with your config.

It never records the text of your shell commands or their output, keys that
match no binding, the names of other apps or their windows, or your shell
environment. Labels and key combos are your own config, so look over a log
excerpt before you attach it to an issue.
