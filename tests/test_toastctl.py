import os
import sys

import pytest

import toastctl


def test_classify_path_ignores_unknown():
    assert toastctl.classify_path("/a/b/notes.txt") is None


def test_classify_path_screenshot_and_recording():
    assert toastctl.classify_path("/a/b/x.png") == "screenshot"
    assert toastctl.classify_path("/a/b/x.webp") == "screenshot"
    assert toastctl.classify_path("/a/b/x.mp4") == "recording"


def test_resolve_new_name_keeps_extension():
    assert (
        toastctl.resolve_new_name("holiday", "/d/Screenshot from 2026.png")
        == "holiday.png"
    )


def test_resolve_new_name_keeps_typed_extension():
    assert (
        toastctl.resolve_new_name("holiday.jpg", "/d/Screenshot from 2026.png")
        == "holiday.jpg"
    )


def test_rename_file_refuses_existing_target(tmp_path):
    src = tmp_path / "a.png"
    dst = tmp_path / "b.png"
    src.write_bytes(b"x")
    dst.write_bytes(b"y")
    with pytest.raises(ValueError):
        toastctl.rename_file(str(src), "b.png")


def test_rename_file_rejects_bad_names(tmp_path):
    src = tmp_path / "a.png"
    src.write_bytes(b"x")
    for bad in ("", "../up", "a/b"):
        with pytest.raises(ValueError):
            toastctl.rename_file(str(src), bad)


def test_rename_file_returns_new_path(tmp_path):
    src = tmp_path / "a.png"
    src.write_bytes(b"x")
    new = toastctl.rename_file(str(src), "renamed.png")
    assert new == str(tmp_path / "renamed.png")
    assert (tmp_path / "renamed.png").exists()


def test_move_tracker_suppresses_paired_move():
    t = toastctl.MoveTracker()
    t.note_from(42)
    assert t.consume_to(42) is True  # internal rename: suppress
    assert t.consume_to(42) is False  # already consumed


def test_move_tracker_emits_unpaired_move():
    t = toastctl.MoveTracker()
    assert t.consume_to(99) is False  # external drop-in: emit
