# quiet-spotlight

[![test](https://github.com/obaid/quiet-spotlight/actions/workflows/test.yml/badge.svg)](https://github.com/obaid/quiet-spotlight/actions/workflows/test.yml)
[![release](https://img.shields.io/github/v/release/obaid/quiet-spotlight)](https://github.com/obaid/quiet-spotlight/releases/latest)
![macOS 12+](https://img.shields.io/badge/macOS-12%2B-black)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

### Your Mac isn't slow. Spotlight is indexing your coding agents.

![Spotlight at ~120% CPU while agents run; quiet-spotlight stops it indexing ~1.9M agent, toolchain and cache files.](docs/social-preview.png)

Running a few Claude Code, Codex or Cursor agents and your MacBook crawls? Open
**Activity Monitor** and sort by CPU. If `mds_stores`, `mds` or `mdsync` sit near the
top, Spotlight is chasing every session log, worktree, checkpoint and package cache
your agents write: hundreds of thousands of files you'll never search for with ⌘Space.

`quiet-spotlight` finds those folders and tells Spotlight to skip them.
One script, no dependencies, undo built in.

## 10-second check

Read-only, no `sudo`, changes nothing:

```sh
curl -fsSL \
  https://raw.githubusercontent.com/obaid/quiet-spotlight/main/quiet-spotlight | bash
```

It shows how much CPU Spotlight is burning right now, then every agent, toolchain and
cache folder on your Mac and how many of its files Spotlight has indexed:

```
Spotlight right now: 134% CPU (mds, mds_stores, mdsync, mdworker)

agents
  Claude Code            ~/.claude                       indexed (~17876 items)
  Cursor agent           ~/.cursor                       indexed (~32875 items)
toolchains
  rbenv                  ~/.rbenv                        indexed (~430313 items)
  Gradle                 ~/.gradle                       indexed (~411513 items)
  nvm                    ~/.nvm                          indexed (~222041 items)
caches
  Xcode (DerivedData…)   ~/Library/Developer             indexed (~311683 items)
  App caches             ~/Library/Caches                indexed (~135244 items)
...
```

## Fix it

```sh
U=https://github.com/obaid/quiet-spotlight/releases/latest/download
curl -fsSLO $U/quiet-spotlight && curl -fsSLO $U/quiet-spotlight.sha256
shasum -a 256 -c quiet-spotlight.sha256 && chmod +x quiet-spotlight

sudo ./quiet-spotlight apply   # exclude them (backs up Spotlight's settings first)
sudo ./quiet-spotlight undo    # changed your mind? removes exactly what it added
```

Read the script before you run it with `sudo`; it's one bash file, and the checksum
step stops you if the download is incomplete or doesn't match the release.
`apply` needs **Full Disk Access** for your terminal app (System Settings → Privacy &
Security → Full Disk Access), because Spotlight's settings file is protected. If it
can't read the file it stops and tells you; nothing is changed.

## Results

On a 24 GB Apple Silicon Mac running Codex and Claude Code all day:

- **Before:** Spotlight's processes (`mds`, `mds_stores`, `mdsync`) sat at **~120% CPU**.
- **After:** the agent, toolchain and cache folders went from **~1.9 million** indexed
  files to **0** (`~/.rbenv` 430k, `~/.gradle` 411k, Xcode 312k, `~/.nvm` 222k, ...).

How much CPU you get back depends on what else is churning. Browsers are a big one:
a busy Chrome profile can rewrite over a thousand cache files in ten minutes. Run the
scan before and after and compare the "Spotlight right now" line.

## Prefer to do it by hand?

This started from [a post by @blewtheapex](https://x.com/blewtheapex/status/2130659057555980774),
which has the manual version:

- **System Settings → Spotlight → Search Privacy → +** and add the folder.
  Press ⌘⇧. in the picker to see hidden folders like `~/.claude`.
- Put agent worktrees in a folder whose name ends in `.noindex`; Spotlight skips it.
- Exclude worktrees and build output from Time Machine too: your code is in git.

`quiet-spotlight` does the first one for about 60 known agent, toolchain and cache
folders at once, and can undo it.

## Options

| Option | What it does |
|---|---|
| `--only agents,toolchains,caches` | apply just some categories (default: all three) |
| `--include-projects` | also exclude project folders: `~/Development`, `~/code`, `~/src`, `~/Projects`, ... |
| `--plist <path>` / `--home <path>` | run against a copy, for testing (refused under `sudo`) |

## What it excludes

Only folders that exist on your Mac, and only these kinds:

- **agents**: Claude Code (`~/.claude`, worktrees, desktop app), Codex (`~/.codex`,
  worktrees, app), Cursor, Gemini CLI, Windsurf/Codeium, Aider, GitHub Copilot CLI,
  Factory, opencode, Continue, Goose, Grok CLI, Amp, Kiro, Qwen Code, Cline, Crush
- **toolchains**: nvm, fnm, Volta, pyenv, rbenv, asdf, mise, Cargo, rustup, Go modules,
  Gradle, Maven, Bun, Deno, Dart/Flutter, CocoaPods, Android SDK, SDKMAN, conda, Expo
- **caches**: `~/Library/Caches`, `~/.cache`, npm, Yarn, pnpm, Xcode
  (`~/Library/Developer`), Ollama, LM Studio

The full list is the `CATALOG` block at the top of the script. Missing your agent?
Open a PR that adds one line.

### What you give up

Files in excluded folders stop showing up in Spotlight, Finder search, Raycast and
Alfred. For agent state, toolchains and caches that's almost always fine: you find
those with your editor, `rg` or `find`, not Spotlight.

**Project folders are not excluded unless you pass `--include-projects`.** That's
where the biggest churn is (`node_modules`, build output, agent worktrees), but it's
also where you might search for your own code. Your call.

## Time Machine and backup disks

Spotlight also indexes your Time Machine disk, and every hourly backup gives it more
to chew through. `quiet-spotlight` shows whether yours is indexed but doesn't change
it. To turn it off:

```sh
sudo mdutil -i off "/Volumes/<your backup disk>"
```

You lose searching inside Time Machine's restore browser; browsing and restoring
still work. Two things we learned the hard way:

- **Don't use `mdutil -X` or `mdutil -E` on it.** The "indexing off" setting lives
  inside the index folder, so deleting the index also deletes the setting, and
  Spotlight starts re-indexing the whole disk from scratch.
- `mdutil -s` may keep saying "Indexing enabled" afterwards even though indexing has
  stopped. Check `mds_stores` CPU instead.

## How it works

Spotlight keeps its per-volume settings in
`/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist`. The Search Privacy
list in System Settings is its `Exclusions` array. `apply`:

1. checks the file is a valid plist and `Exclusions` is an array; otherwise stops
2. backs it up to `/Library/Application Support/quiet-spotlight/`
3. appends each folder that isn't already covered (by itself or a parent folder)
4. records what it added in `added.txt`, so `undo` removes only those entries and
   leaves your own exclusions alone
5. restarts `mds` so Spotlight picks up the change

Spotlight then drops those folders from its index over the next few minutes; expect
some indexer CPU while it does.

This file isn't a documented API. It's what System Settings writes. So far it's been
tested on macOS 26 and 27, and Apple could change it in any release. The script checks
its shape before every write and stops on anything unexpected. The manual fallback
is always System Settings → Spotlight → Search Privacy → **+**.

## Requirements

macOS 12 or later, the built-in bash, and admin rights for `apply`/`undo`.

## Tests

```sh
bash tests/run.sh
```

The tests run every command against a fake home folder and a scratch plist,
including paths with spaces and apostrophes. They never touch your real Spotlight
settings and don't need `sudo`.

## License

MIT
