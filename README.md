# quiet-spotlight

**Stop Spotlight from melting your Mac while coding agents run.**

Claude Code, Codex, Cursor, Gemini CLI and friends write thousands of files a minute:
session logs, worktrees, checkpoints, package installs, build caches. macOS Spotlight
tries to index every one of them. On a busy dev machine that means `mds_stores`,
`mds` and `mdsync` sitting at 50–100%+ CPU all day, fans on, and everything else
feeling slow.

`quiet-spotlight` finds the agent, toolchain and cache folders on your Mac and adds
them to Spotlight's exclusion list (the same list as **System Settings → Spotlight →
Search Privacy**). One command, reversible, no dependencies.

```
$ ./quiet-spotlight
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
Run sudo ./quiet-spotlight apply to exclude these folders from Spotlight.
```

## Results

Measured on a Mac running Codex and Claude Code all day:

| Spotlight CPU (mds + mds_stores + mdsync) | Before | After |
|---|---|---|
| One 24 GB Apple Silicon Mac | ~120% sustained (mds_stores alone 30–68%) | ~2–4% |

That machine also turned off indexing on its Time Machine disk at the same time (see
[below](#time-machine-and-backup-disks)), so the two changes together produced this
number. One machine is not a benchmark: run `quiet-spotlight` first and look at the
item counts on yours.

## Install and run

```sh
curl -fsSLO \
  https://github.com/obaid/quiet-spotlight/releases/download/v0.1.0/quiet-spotlight
shasum -a 256 quiet-spotlight   # compare with the SHA-256 on the release page
chmod +x quiet-spotlight

./quiet-spotlight              # scan: read-only, shows what it would exclude
sudo ./quiet-spotlight apply   # add the exclusions
sudo ./quiet-spotlight undo    # remove exactly what it added
```

Read the script before you run it with `sudo`. It's one bash file, about 500 lines.

`apply` needs **Full Disk Access** for your terminal app (System Settings → Privacy &
Security → Full Disk Access), because Spotlight's settings file is protected. If it
can't read the file it stops and tells you; nothing is changed.

### Options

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
