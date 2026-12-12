# Screenshot Toast

A DMS plugin that shows a bottom-centre toast when a screenshot or screen
recording is saved, with an editable filename, **Open** (default app) and
**Show in folder** buttons.

```
┌────────────────────────────────────────────────────┐
│  Screenshot saved                                   │
│  Screenshot from 2026-12-12 17-38-00.png  [Open] [Show in folder]  │
└────────────────────────────────────────────────────┘
```

The card is macOS-style frosted glass: niri blurs what's behind it through the
ext-background-effect protocol (only while DMS blur is on; otherwise the card
turns near-opaque), with a thumbnail of the screenshot on the left. Cards rise
in on a spring, restack with a spring, and fade and shrink away.

- Click the thumbnail or **Open** to open the file.
- Click the filename to rename it in place (Enter commits, Esc cancels; the
  stem is preselected so the extension is kept).
- Hover a card to show its close button; swipe it sideways to dismiss it.

Toasts form a deck at the bottom centre: the newest card is in front and
older ones tuck in behind it, a little smaller, with a sliver of each peeking
out above (up to two deep; cap 5). Hovering the deck fans it out into a list
and pauses every timer; moving away folds it back. Each card dismisses after
7 seconds.

## niri's own screenshot notification

niri always sends a "Screenshot captured / You can paste the image from the
clipboard." notification and has no option to turn it off. A DMS notification
rule drops it instead (`notificationRules` in
`~/.config/DankMaterialShell/settings.json`): summary is exactly
`Screenshot captured` and body contains `paste the image from the clipboard`,
action `ignore`. You can see it under Settings → Notifications → Rules.

## How it works

- `toastctl.py watch` is a stdlib inotify watcher (via `ctypes`) on
  `~/Pictures/Screenshots` and `~/Videos/gpu-screenrecordings`. It prints one
  path per line when a `.png/.jpg/.webp` or `.mp4/.webm/.mkv/.mov` file is
  closed for writing (or atomically renamed in), and suppresses internal
  renames so a toast's own rename doesn't re-toast.
- The DMS `daemon` plugin runs that watcher as a child `Process` and renders
  the toasts in a `PanelWindow` (layer-shell overlay) at the bottom-centre.
- Actions: **Open** → `xdg-open <path>`; **Show in folder** → `xdg-open <dir>`;
  **rename** → `toastctl.py rename <path> <name>`.

No capture keybinds are changed: niri's `Print` and gpu-screen-recorder's
`Mod+Alt+R` keep working as before.

## Install

```sh
ln -sfn "$(pwd)/dms-plugin" ~/.config/dms/plugins/screenshotToast
dms ipc call plugins enable screenshotToast
dms restart   # clears the QML component cache (plugins reload alone is not enough)
```

## Tests

```sh
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 python3 -m pytest tests/ -v
```

(`PYTEST_DISABLE_PLUGIN_AUTOLOAD=1` works around a broken
`platformdirs.pytest_plugin` entry point in this environment.)
