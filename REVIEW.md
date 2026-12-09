# Review rules

- `die` inside `$(...)` only exits the subshell: every `x="$(fn)"` that can die needs `|| exit 1`.
- Never pass user paths through PlistBuddy commands (quotes break parsing); use `plutil` with the value as an argument.
- Compare paths with `norm` (case, `//`, trailing `/`, `/System/Volumes/Data`), never as raw strings.
- Anything written while running as root goes in a private, root-owned, non-symlink state dir.
- Test fixtures use a home path with a space and an apostrophe; new commands get a test against a scratch plist.
- Never use `mdutil -X`/`-E` to turn indexing off: they delete the setting along with the index.
