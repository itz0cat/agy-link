# agy-link

Link each project folder to an Antigravity (`agy`) conversation so it auto-resumes.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![ShellCheck](https://github.com/itz0cat/agy-link/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/itz0cat/agy-link/actions/workflows/shellcheck.yml)

Every time you open a project in the terminal, `agy` starts a fresh session and makes you run `/resume` and pick your conversation from a list. `agy-link` fixes that by saving a `.agy-session` file in your project folder. Link a folder once, and running plain `agy` inside it (or any subfolder) automatically resumes the linked conversation.

## Screenshots

![agy-link real terminal output](docs/screenshots/agy-link-demo.png)

![agy-link terminal animation](docs/screenshots/agy-link-demo.gif)

## Before & After

**Before:**

```sh
cd ~/projects/my-app
agy
# Starts a brand new session -> type /resume -> scroll and pick your thread
```

**After:**

```sh
cd ~/projects/my-app
agy-link            # once
agy                 # automatically resumes the linked conversation
```

## Demo

```console
$ cd ~/projects/my-app
$ agy-link
Linked /home/user/projects/my-app -> 9f8c2a1b-4d3e-4a12-8b90-123456789abc
Add .agy-session to .gitignore? [y/N] y
Added .agy-session to /home/user/projects/my-app/.gitignore

$ agy --dangerously-skip-permissions
# Runs: command agy --conversation "9f8c2a1b-4d3e-4a12-8b90-123456789abc" --dangerously-skip-permissions

$ agy-unlink
Unlinked /home/user/projects/my-app (was 9f8c2a1b-4d3e-4a12-8b90-123456789abc)
```

## Install

### One-line install

```sh
curl -fsSL https://raw.githubusercontent.com/itz0cat/agy-link/main/install.sh | bash
```

Then restart your shell or run:

```sh
source "$HOME/.local/share/agy-link/agy-link.sh"
```

### Manual install

```sh
git clone https://github.com/itz0cat/agy-link.git
cd agy-link
./install.sh
```

Works on Termux Debian, standard Linux, and macOS with `bash` and `zsh`.

### Uninstall

```sh
~/.local/share/agy-link/uninstall.sh
```

Pass `--purge` to also remove `~/.config/agy-link`.

## Usage

### `agy-link`

Link the current folder to its most recent `agy` conversation from `~/.gemini/antigravity-cli/cache/last_conversations.json`:

```sh
agy-link
```

Options:
- `-f`, `--force` — overwrite an existing `.agy-session` without asking
- `--gitignore` — add `.agy-session` to `.gitignore` if in a git repo
- `--no-gitignore` — skip the `.gitignore` prompt

### `agy-link <id>`

Link the current folder to a specific conversation ID:

```sh
agy-link 9f8c2a1b-4d3e-4a12-8b90-123456789abc
```

### `agy`

Once linked, run `agy` normally. All flags pass right through:

```sh
agy --dangerously-skip-permissions
```

If you pass your own conversation flag (`-c`, `--continue`, `-r`, `--resume`, or `--conversation`), or a subcommand (`agy conversations list`, `agy --help`, etc.), the wrapper passes your command straight through without adding another `--conversation`.

### `agy-status`

Check whether the current folder (or a parent folder) is linked and to which ID:

```sh
agy-status
```

### `agy-list`

List all linked folders from `~/.config/agy-link/index` and clean up any stale entries:

```sh
agy-list
```

### `agy-unlink`

Remove `.agy-session` from the current folder and remove it from the global index:

```sh
agy-unlink
```

## How It Works

1. `install.sh` copies the scripts to `~/.local/share/agy-link` and adds a single `source` line to `~/.bashrc` and `~/.zshrc`.
2. `agy-link` reads `~/.gemini/antigravity-cli/cache/last_conversations.json` (using `jq` if installed, or a built-in `python3` / `awk` fallback) to find the latest conversation ID for `$PWD`, writes it to `.agy-session`, and records the folder in `~/.config/agy-link/index`.
3. The `agy` shell function walks up from `$PWD` to `/` looking for `.agy-session` (just like `git` looks for `.git`). If found, it runs `command agy --conversation "<id>" "$@"`.

## Troubleshooting

- **`agy` says the conversation was not found**: The conversation may have been deleted or cleaned up. When running interactively, `agy-link` warns you and offers to unlink `.agy-session`. You can also run `agy-unlink` manually.
- **`cache file not found` or `no cached conversation found`**: Run `agy` in the folder at least once so `agy` populates `last_conversations.json`, or pass an ID directly with `agy-link <id>`.
- **New shell doesn't have `agy-link`**: Make sure `~/.bashrc` or `~/.zshrc` has the `source "$HOME/.local/share/agy-link/agy-link.sh"` line and reload your shell (`source ~/.bashrc` or `source ~/.zshrc`).
- **No `jq` installed**: `agy-link` includes `python3` and `awk` fallbacks for reading the cache file. If you still hit parsing issues on a minimal system, install `jq`.

## FAQ

**Does `agy-link` modify `agy` itself?**
No. It only wraps `agy` with a shell function and passes `--conversation <id>` when a `.agy-session` file is present.

**Does it work in subfolders?**
Yes. Just like `git`, `agy` walks up parent directories until it finds `.agy-session`.

**Should I commit `.agy-session` to git?**
Usually no, because conversation IDs are local to your machine. `agy-link` offers to add `.agy-session` to `.gitignore` when you link inside a git repository.

**Can I still start a brand-new conversation or use `-c`?**
Yes. Run `agy -c` to use `agy`'s built-in latest conversation flag, or `agy --new-project` / `agy --conversation <other-id>` and the wrapper will stay out of the way.

## Contact

Questions or feedback? Reach out at `itz0cat@proton.me` or join the Discord at [dsc.gg/itz0cat](https://dsc.gg/itz0cat).
