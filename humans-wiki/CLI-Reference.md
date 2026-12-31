`nyxuri` manages installation, snapshots and diagnostics. Interactive deployments create a snapshot in `~/.config/nyxuri/backups/` by default.

> Users on the legacy Bash layout (before v3.1) must run the current bootstrap entrypoint before using these commands.

---

## Plugin verbs

| Command | Description |
| :--- | :--- |
| `nyxuri list [plugin] [--json]` | Every plugin with its switch state and active form, or one plugin in detail; `--json` adds third-party source data |
| `nyxuri on <plugin> [--form <name>]` | Enable a plugin (dependencies and missing packages disclosed first); same as `enable` |
| `nyxuri off <plugin> [--cascade]` | Disable a plugin — custom files archived, managed files wiped; same as `disable` |
| `nyxuri use <plugin> [list\|<form>\|save\|edit\|delete\|slots\|slot <axis> <name>]` | Switch / manage forms (see [Forms & Slot Axes](Forms)) |
| `nyxuri doctor [plugin] [--json] [--no-color] [--strict]` | Three-state reconciliation (`Synced` / `Drifted` / `Ghost`) plus a system checkup; `--strict` promotes warnings to failures |
| `nyxuri add <git-url[#subpath]\|local-dir\|repo/plugin> [--path <subpath>] [--ref <branch>] [--enable]` | Install a third-party plugin: clone → validate → place under `~/.local/share/nyxuri/plugins/` → record its source; no hooks, no sudo |
| `nyxuri remove <plugin> [-y]` | Remove a third-party plugin and its managed files / source record |
| `nyxuri update <plugin> [-y] \| --check [<plugin>] [--json] \| --all [-y] [--json]` | Update third-party plugins; `--check` previews, non-fast-forward is refused, failed validation rolls back |
| `nyxuri repo <list\|add\|edit\|remove\|enable\|disable\|refresh\|browse>` | Manage plugin repositories and browse their catalogs offline |

Everything on the desktop is a plugin — including wallpapers: `nyxuri on wallpapers`
deploys the built-in fallback into `~/Pictures/Wallpapers`; the full video pack is
user-domain content installed via `plugins/wallpapers/hooks/install-pack`.

---

## Deployment & themes

| Command | Description |
| :--- | :--- |
| `nyxuri install [full\|config]` | Legacy full pipeline (configs + wallpapers plugin + hook replay), or configs only |
| `nyxuri update [--force\|--no-deploy] [--to <tag\|commit>]` | Update source; force config deployment or skip it; pin a version |
| `nyxuri theme [toggle\|dark\|light\|sync\|status [--json]]` | Switch or sync the dark/light axis; `status --json` reports each source's probe |
| `nyxuri shell [get\|set <noctalia\|nyxuri-shell> [bin_path]\|switch [<target> [bin_path]]\|restart\|deps [-y]\|status [--json]]` | Inspect or hot-switch the desktop shell slot; `restart` hard-restarts the running shell; `deps` checks/installs runtime deps; `status --json` is the machine-readable view (experimental) |
| `nyxuri tool [--exec\|--json] <action>` | Resolve a tool action (`launcher` / `translate` / `wallpaper-picker`); `--exec` runs it, `--json` prints source/path/args |

---

## Supply

| Command | Description |
| :--- | :--- |
| `nyxuri deps [core]` | Core dependency checklist (the everyday-apps installer is retired — install plugins with `nyxuri on <plugin>` instead) |
| `nyxuri pkg <install\|upgrade\|remove\|search\|info\|installed>` | Direct package management; search accepts `aur` / `pac` prefixes |
| `nyxuri clean [-n] [--only <tasks>]` | Cache sweeper; `-n` previews only |

---

## Snapshots

| Command | Description |
| :--- | :--- |
| `nyxuri snapshot [note]` | Save current config state |
| `nyxuri snapshot list` | List snapshots |
| `nyxuri snapshot delete [index]` | Delete snapshots (multi-select if no index) |
| `nyxuri rollback [index] [--keep-custom]` | Restore a snapshot, optionally keeping custom files |

---

## System

| Command | Description |
| :--- | :--- |
| `nyxuri doctor [plugin] [--json] [--no-color] [--strict]` | Plugin reconciliation + dependency and system health check |
| `nyxuri bug` | Export a diagnostic report |
| `nyxuri test` | Developer sandbox deploy (no backup, keeps monitor.kdl) |
| `nyxuri uninstall [--all]` | Checkbox uninstall — pick what gets cleaned; `--all` skips the checklist and selects everything (configs are not archived) |
| `nyxuri help` | Show CLI help and usage |

---

## Retired names (KM3.5)

`deploy` `backup` `restore` `purge` `recommended` `apps` `wp` `wallpapers`
`report` and the module verbs `greeter` `fcitx` `gtk` `fisher` are gone — they are
plain unknown commands now. Use the plugin verbs (`on` / `off` / `use`) and the state
verbs (`snapshot` / `rollback` / `uninstall`) instead. `update` with a plugin argument
and `remove` now belong to the third-party plugin verbs above; `preset` and `--preset`
were retired in favour of `use` / `--form`.

---

## Fish shell helpers

Provided in `plugins/fish/config.fish`:

| Helper | Description |
| :--- | :--- |
| `proxy_on [port\|addr]` | Enable terminal proxy (default `127.0.0.1:7890`) |
| `proxy_off` | Clear proxy environment variables |
| `proxy_status` | Check proxy env, connectivity and IP location |
| `up` / `update` | Alias for `nyxuri pkg upgrade` |
| `in [pkg]` | Install package(s), or launch `se` when given no arguments |
| `se [keyword]` | Fuzzy-search and install packages (`aur` / `pac` prefix supported) |
| `un [keyword]` | Fuzzy-search and remove installed packages |
| `clean [-n]` | Alias for `nyxuri clean` (`-n` previews only) |
