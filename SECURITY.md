# Security

## Reporting a problem

Please don't open a public issue. Use **Report a vulnerability** on this repository's [Security tab](https://github.com/dorvillethiago/iro-shell/security), which only the maintainer can read.

Say what happens, how to reproduce it, and which version you have (`git -C ~/dotfiles rev-parse HEAD`). Never include a real password. This is a spare-time project, so there is no promised response time.

## Supported version

Only the latest `main` gets fixes. `iros update` installs it.

## What matters most

- Getting past the lock screen, or seeing what it should hide (notification texts, the desktop).
- Text from outside (notifications, Wi-Fi and Bluetooth names, track titles, web app sites) that runs something or loads something from the internet.
- Bluetooth pairing without the user's yes.
- The installer or `iros` changing the system without asking, or losing files.

Album art and web app icons do load from the internet; the [README](README.md#-privacy--security) lists this. Bugs in niri, QuickShell, swaylock or Fedora packages belong to those projects, unless Iro Shell's use of them causes the problem.
