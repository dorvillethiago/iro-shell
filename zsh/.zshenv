# Read by every zsh (login, non-interactive, scripts), unlike .zshrc.
# PATH lives here so the desktop session started by a login screen, and
# anything it launches (Super+Z → zed, starship, iros), sees ~/.local/bin.
typeset -U path   # keep entries unique
path=("$HOME/.local/bin" "$HOME/bin" $path)
export PATH
