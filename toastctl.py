#!/usr/bin/env python3
"""Screenshot/recording toast helper.

Subcommands:
    rename <path> <newname>   rename a captured file in place (keeps extension)
    watch [dir ...]           (Task 2) inotify loop emitting new-file paths

Pure helpers (classify_path, resolve_new_name, rename_file, MoveTracker) are
unit-tested; `watch` is exercised by tests/test_watch.py.
"""

import os
import sys
from pathlib import Path

SCREENSHOT_EXTS = {".png", ".jpg", ".jpeg", ".webp"}
RECORDING_EXTS = {".mp4", ".webm", ".mkv", ".mov"}


def classify_path(path: str) -> str | None:
    ext = os.path.splitext(path)[1].lower()
    if ext in SCREENSHOT_EXTS:
        return "screenshot"
    if ext in RECORDING_EXTS:
        return "recording"
    return None


def resolve_new_name(new_name: str, src: str) -> str:
    new_name = new_name.strip()
    if "." not in os.path.basename(new_name):
        new_name = new_name + os.path.splitext(src)[1]
    return new_name


def rename_file(src: str, new_name: str) -> str:
    if not new_name or not new_name.strip():
        raise ValueError("name is empty")
    if (
        os.path.basename(new_name) in ("", ".", "..")
        or "/" in new_name
        or "\\" in new_name
        or ".." in new_name
    ):
        raise ValueError("invalid name")

    target_name = resolve_new_name(new_name, src)
    src_path = Path(src)
    if not src_path.exists():
        raise ValueError("source does not exist")
    target = src_path.with_name(target_name)
    if target.exists() and target != src_path:
        raise ValueError(f"{target.name} already exists")
    if target == src_path:
        return str(target)

    os.replace(src_path, target)
    return str(target)


class MoveTracker:
    """Dedupes inotify IN_MOVED_FROM/IN_MOVED_TO cookie pairs."""

    def __init__(self):
        self._cookies = set()

    def note_from(self, cookie: int) -> None:
        self._cookies.add(cookie)

    def consume_to(self, cookie: int) -> bool:
        if cookie in self._cookies:
            self._cookies.discard(cookie)
            return True
        return False


def main(argv):
    if len(argv) < 2:
        print("usage: toastctl.py rename <path> <newname>", file=sys.stderr)
        return 2
    cmd = argv[1]
    if cmd == "rename":
        if len(argv) != 4:
            print("usage: toastctl.py rename <path> <newname>", file=sys.stderr)
            return 2
        try:
            new_path = rename_file(argv[2], argv[3])
        except ValueError as exc:
            # stdout so the QML SplitParser sees the error line.
            print(f"ERROR: {exc}")
            return 1
        print(new_path)
        return 0
    print(f"unknown command: {cmd}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
