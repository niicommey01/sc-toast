#!/usr/bin/env python3
"""Screenshot/recording toast helper.

Subcommands:
    rename <path> <newname>   rename a captured file in place (keeps extension)
    watch [dir ...]           (Task 2) inotify loop emitting new-file paths

Pure helpers (classify_path, resolve_new_name, rename_file, MoveTracker) are
unit-tested; `watch` is exercised by tests/test_watch.py.
"""

import ctypes
import os
import signal
import sys
import time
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


DEFAULT_DIRS = [
    "~/Pictures/Screenshots",
    "~/Videos/gpu-screenrecordings",
]

# --- inotify (stdlib only, via ctypes) ---
IN_CLOEXEC = 0o2000000
IN_NONBLOCK = 0o4000
IN_CLOSE_WRITE = 0x00000008
IN_MOVED_FROM = 0x00000040
IN_MOVED_TO = 0x00000080
_WATCH_MASK = IN_CLOSE_WRITE | IN_MOVED_FROM | IN_MOVED_TO

_libc = ctypes.CDLL(None, use_errno=True)
_libc.inotify_init1.argtypes = [ctypes.c_int]
_libc.inotify_init1.restype = ctypes.c_int
_libc.inotify_add_watch.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
_libc.inotify_add_watch.restype = ctypes.c_int
_libc.read.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_size_t]
_libc.read.restype = ctypes.c_ssize_t


class _InotifyEvent(ctypes.Structure):
    _fields_ = [
        ("wd", ctypes.c_int),
        ("mask", ctypes.c_uint32),
        ("cookie", ctypes.c_uint32),
        ("len", ctypes.c_uint32),
    ]


def _iter_events(data: bytes):
    size = ctypes.sizeof(_InotifyEvent)
    offset = 0
    while offset + size <= len(data):
        evt = _InotifyEvent.from_buffer_copy(data, offset)
        raw_name = data[offset + size : offset + size + evt.len]
        name = raw_name.split(b"\0", 1)[0].decode("utf-8", "replace")
        offset += size + evt.len
        yield evt, name


def watch(dirs):
    """Block forever, printing one absolute path per emitted file."""
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    fd = _libc.inotify_init1(IN_CLOEXEC | IN_NONBLOCK)
    if fd < 0:
        raise OSError("inotify_init1 failed")

    wd_map = {}
    for d in dirs:
        d = os.path.expanduser(d)
        if not os.path.isdir(d):
            continue
        wd = _libc.inotify_add_watch(fd, os.fsencode(d), _WATCH_MASK)
        if wd >= 0:
            wd_map[wd] = d
    if not wd_map:
        raise OSError("no watchable directories")

    tracker = MoveTracker()
    buf = ctypes.create_string_buffer(65536)
    last_keepalive = time.monotonic()
    print("READY", flush=True)
    while True:
        n = _libc.read(fd, buf, len(buf))
        if n > 0:
            for evt, name in _iter_events(buf.raw[:n]):
                d = wd_map.get(evt.wd)
                if d is None or not name:
                    continue
                if evt.mask & IN_CLOSE_WRITE:
                    if classify_path(name) is not None:
                        print(os.path.join(d, name), flush=True)
                elif evt.mask & IN_MOVED_FROM:
                    tracker.note_from(evt.cookie)
                elif evt.mask & IN_MOVED_TO:
                    if classify_path(name) is not None and not tracker.consume_to(evt.cookie):
                        print(os.path.join(d, name), flush=True)
        else:
            time.sleep(0.2)

        # Keepalive: if the parent pipe is gone, the write raises SIGPIPE and
        # we die instead of lingering as an orphan.
        if time.monotonic() - last_keepalive >= 30:
            print("", flush=True)
            last_keepalive = time.monotonic()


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
    if cmd == "watch":
        dirs = argv[2:] or DEFAULT_DIRS
        try:
            watch(dirs)
        except OSError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 1
        return 0
    print(f"unknown command: {cmd}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
