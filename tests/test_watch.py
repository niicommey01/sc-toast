import os
import select
import subprocess
import sys
import time

import toastctl

REPO = os.path.dirname(os.path.abspath(toastctl.__file__))


def _read_line_timeout(proc, timeout):
    end = time.time() + timeout
    while time.time() < end:
        ready, _, _ = select.select([proc.stdout], [], [], 0.1)
        if ready:
            line = proc.stdout.readline()
            if line == "":
                return None  # EOF
            return line
    return None


def test_watch_emits_closed_file(tmp_path):
    d = tmp_path / "shots"
    d.mkdir()
    proc = subprocess.Popen(
        [sys.executable, "-m", "toastctl", "watch", str(d)],
        cwd=REPO,
        stdout=subprocess.PIPE,
        text=True,
    )
    try:
        # Wait for the watcher to establish its inotify watch.
        ready = _read_line_timeout(proc, 3.0)
        assert ready is not None and ready.strip() == "READY"

        # Direct write + close triggers IN_CLOSE_WRITE.
        p = d / "Screenshot from 2026-12-12 12-00-00.png"
        p.write_bytes(b"\x89PNG")
        line = _read_line_timeout(proc, 3.0)
        assert line is not None and line.strip().endswith(p.name)

        # An unknown file must NOT emit.
        (d / "notes.txt").write_bytes(b"hi")
        assert _read_line_timeout(proc, 1.0) is None
    finally:
        proc.terminate()
        proc.wait(timeout=3)
