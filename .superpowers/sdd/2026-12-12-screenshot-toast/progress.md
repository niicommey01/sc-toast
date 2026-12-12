# SDD ledger — plan: /home/nii01/kitchen/pc-setup/docs/superpowers/plans/2026-12-12-screenshot-toast.md

Repo: /home/nii01/kitchen/screenshot-toast (fresh repo, created at user request "create a repo for it in ~/kitchen").

Ruling: scriptPath moves from /home/nii01/kitchen/pc-setup/screenshot-toast to /home/nii01/kitchen/screenshot-toast — the repo now lives in ~/kitchen as requested — cost if wrong: a stale absolute path in the QML breaks the watcher (cheap to fix).

Task 1: complete (commits 9c5d005..1c23213, tests: PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 python3 -m pytest tests/test_toastctl.py -v → 9 passed)
Ruling: pytest needs PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 — a broken platformdirs.pytest_plugin entry point in the env otherwise crashes collection — cost if wrong: none to users, only a test-runner flag.
Task 2: complete (commits 1c23213..a16f086, tests: PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 python3 -m pytest tests/ -v → 10 passed)
Ruling: watcher prints "READY" once at startup and an empty line every 30s (keepalive); the QML must filter stdout lines to recognized extensions and ignore READY/empty — cost if wrong: the QML enqueues a bogus "READY" toast.
Task 3: complete (commits a16f086..0fb689f, tests: live load — plugin loads in DMS, toast renders bottom-centre with accent buttons; no QML errors after dms restart)
Ruling: QML delegate must use required property injection (uid/filePath/fileName/title) not model.role — with pragma ComponentBehavior:Bound, model context is unavailable. — cost if wrong: toasts render empty.
Ruling: DMS Theme tokens: use Theme.primary (accent) not Theme.accent (a function), Theme.error not Theme.errorText (dict key). — cost if wrong: QColor undefined warnings, uncolored text.
Ruling: plugins reload re-reads only the top plugin file; a full dms restart is needed to clear the transitive QML component cache (ToastItem.qml). — cost if wrong: stale delegate behavior during iteration.
Task 4: complete (commits 0fb689f..5bc7e34, tests: PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 python3 -m pytest tests/ -q → 10 passed; live: 3 toasts stack bottom-up (accent bands y 888/955/1022), 0 toasts after 6s dismiss, rename suppressed by MoveTracker cookie pairing)
Ruling: PanelWindow needs an explicit height (height: stack.height + 24); a single bottom-anchored PanelWindow does not auto-size to a Column+Repeater (winH stayed 500/100). — cost if wrong: toasts clipped/invisible.
Ruling: dropped the per-toast ElevationShadow — its z:-1 shadow overlapped sibling toasts in the stack; the rounded card surface alone is clean. — cost if wrong: slightly flatter toasts.
Ruling: interactive clicks (inline rename tap, Open, Show in folder) are wired but not exercised headlessly — the rename CLI + xdg-open are verified; a human click is the final check.
