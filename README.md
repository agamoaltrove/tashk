# 🦆 tashk - bash-powered todo manager

**tashk** is a terminal task manager written entirely in **bash**.
The name is a portmanteau of **t**ask + b**ash** + tas**k** —
and yes, it sounds exactly like Daffy Duck saying *"task"*.
That's the point.

A deliberately minimalist tool that stays true to the shell philosophy:
text in, text out, composable with pipes and scripts.

Built as a hobby/learning experiment to explore what's possible
with pure bash — associative arrays, ANSI art, portable date handling,
and CSV as the storage format. No JSON, no databases, no npm install.

![screenshot](img/tashk-default-output.png)

## Features

- **Task CRUD** — add, edit, delete, rename tasks and projects
- **Projects** — organize tasks with `@project` tags
- **Status tracking** — `TODO` / `DONE` with automatic timestamps
- **Due dates** — set deadlines, get visual warnings on overdue
- **Statistics** — per-project completion bars with overdue breakdown
- **Calendar** — monthly view of due tasks, auto-shows next month near month end
- **Colors** — full ANSI output, green for done, yellow for overdue, blue for projects
- **Portable** — auto-detects GNU date vs BSD date
- **No dependencies** — just bash 4+ and standard POSIX tools

## Requirements

| Tool | Minimum |
|------|---------|
| bash | 4.0+ (associative arrays, readarray) |
| date | GNU date **or** BSD date (auto-detected) |
| sed, sort, uniq, grep, tr, wc | POSIX |

That's it. Every system with bash has these.

## Installation

```bash
# 1. Make executable
chmod +x tashk.sh

# 2a. Symlink into PATH
ln -s /path/to/tashk.sh ~/.local/bin/tashk

# 2b. Or add an alias to your .bashrc
echo "alias tashk='/path/to/tashk.sh'" >> ~/.bashrc
```

Run `tashk` once — it creates `~/.tashkrc` and `~/.tasks` automatically.
Edit `~/.tashkrc` to change the data directory, file name, or default project.

## Usage

### No filter — show everything

```
tashk
tashk show all
```

### Task operations

```
tashk add "buy milk"
tashk <UUID> show
tashk <UUID> done
tashk <UUID> todo
tashk <UUID> rename "new description"
tashk <UUID> edit duedate 2026/12/25
tashk <UUID> edit status DONE
tashk <UUID> moveto @project
tashk <UUID> del
```

### Project operations

```
tashk @project show
tashk @project add "task description"
tashk @project done
tashk @project todo
tashk @project rename @newproject
tashk @project moveto @otherproject
tashk @project del
```

### Views

```
tashk stats          # completion bars per project
tashk calendar       # current month (auto-shows next month in last 7 days)
tashk calendar next  # next month
tashk calendar prev  # previous month
tashk calendar 2026/12  # specific month
```

## Output examples

Default view — tasks grouped by project:
```
● crafting (1/3 tasks) - 33% complete
     UUID     Object                                              Due        End
   ● Rt4nBv9x Forge the Dragonbone Longsword using Embersteel    2026/04/28 2026/04/28
   ○ Jk8wQs3z Enchant the Longsword with Frost Rune              2026/05/21
   ○ Wm1pFg5h Brew 3 Elixirs of Invisibility for the heist       2026/05/28
```

Statistics — bars with completion and overdue:

![stats screenshot](img/tashk-stats-output.png)

Calendar — monthly view with colored due dates:

![calendar screenshot](img/tashk-calendar-output.png)

## How it works

- **Storage**: CSV file (`~/.tasks` by default), 7 fields per task
- **Config**: `~/.tashkrc` — plain key=value
- **Runtime**: everything is kept in a bash array, written back to CSV on changes
- **Portability**: GNU/BSD date wrappers detected at startup

## File format

```
"id","status","create_date","end_date","due_date","project","object"
"XzB3UgV9","DONE","1778227200","1778313600","1778313600","quest","Defeat the Goblin King"
```

Timestamps are Unix epoch seconds. The first line is a header and is ignored on load.

## License

MIT — do whatever you want with it.
