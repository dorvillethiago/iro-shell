# Uncoupling Iro from niri: decisions

What was decided on the branch `uncouple-niri` while the owner was away, and why. Newest step last. What is still open is at the end.

## How it is split
| | Decided | Why |
| :--- | :--- | :--- |
| 1 | The shell reads the compositor only through `components/Compositor.qml`; a file per compositor (`Niri.qml`) provides it. | One place to read what a compositor has to offer. A test refuses any other use. |
| 2 | Workspaces get our own short names (`screen`, `index`, `active`, `urgent`, `window`), not niri's. | With niri's names every other backend would have to pretend to be niri. |
| 3 | The scripts use `lib/compositor.py`. Without a compositor it knows nothing and does nothing, instead of failing. | The theme, wallpaper and web app scripts also run in tests, over ssh and during the install. |
| 4 | `column-width.py` stays niri's own, outside the helper. | It is a shortcut for niri's scrolling columns; no other part of Iro calls it. |
| 5 | The starter config calls it through `~/.config/quickshell`, not through the repo's folder. | Iro never changes a user's config again, so what it names has to survive the repo moving. |
