#!/usr/bin/env python3
"""Anchor-based local fixes for hermes-agent's Python source tree.

Replaces the former line-numbered diff (removed): every edit is applied by
locating a stable anchor (a function name or a short exact snippet) instead of
relying on hunk line numbers and surrounding context, so upstream line movement
or a new block in the same function no longer breaks the build.

Each edit checks its own marker first: if the marker is already present the
edit is skipped (upstream landed it, or it is already applied), so the script
is idempotent. A missing anchor is a hard failure naming the edit — never a
silent no-op when the fix silently stopped existing.

Usage: python3 apply-kanban-anchors.py <path-to-python-src-tree>
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(sys.argv[1])

KANBAN_DB = "hermes_cli/kanban_db.py"
KANBAN_WS = "hermes_cli/kanban_db_workspace.py"


def _sub(text: str, old: str, new: str, *, count: int, what: str) -> str:
    """Replace exactly ``count`` occurrences of ``old`` (error on mismatch)."""
    found = text.count(old)
    if found != count:
        raise SystemExit(
            f"anchor moved/broken in {what}: expected {count} occurrence(s) of "
            f"{old.splitlines()[0]!r}, found {found}"
        )
    return text.replace(old, new)


def _insert_before(text: str, anchor: str, block: str, *, what: str) -> str:
    if text.count(anchor) != 1:
        raise SystemExit(
            f"anchor moved/broken in {what}: expected 1 occurrence of "
            f"{anchor.splitlines()[0]!r}, found {text.count(anchor)}"
        )
    return text.replace(anchor, block + anchor, 1)


# ---------------------------------------------------------------------------
# kanban_db.py
# ---------------------------------------------------------------------------

_BOARD_DB_PATHS = '''def _board_db_paths() -> list[Path]:
    """Every board DB under :func:`kanban_home()`: the ``default`` board plus one
    ``<root>/kanban/boards/<slug>/kanban.db`` per named board (created boards with
    no DB yet are included; callers skip non-existent paths)."""
    paths = [kanban_home() / "kanban.db"]
    try:
        entries = sorted(boards_root().iterdir())
    except OSError:
        return paths
    for entry in entries:
        if entry.is_dir():
            paths.append(entry / "kanban.db")
    return paths


'''

_MISSING_ANY_BOARD = '''def _missing_task_ids_any_board(ids: Iterable[str]) -> list[str]:
    """Subset of ``ids`` (order kept) that exists on NO board under
    :func:`kanban_home()` — the plain :func:`_missing_task_ids` widened across
    boards.

    A completion summary legitimately names cards that live on another board
    (this host runs several), and those are unresolvable against the completing
    board alone. Resolving per board first turns them from
    ``suspected_hallucinated_references`` hits — whose advisory diagnostic can
    trigger a reclaim of a still-running worker — into what they are: real
    references. Advisory path only: a board that cannot be read leaves its ids
    counted as missing, so the false-negative side stays cheap.
    """
    ids = list(ids)
    if not ids:
        return []
    missing = set(ids)
    for path in _board_db_paths():
        if not missing:
            break
        if not path.exists():
            continue
        try:
            conn = sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)
        except sqlite3.Error:
            continue
        try:
            placeholders = ",".join("?" * len(missing))
            rows = conn.execute(
                f"SELECT id FROM tasks WHERE id IN ({placeholders})", sorted(missing)
            ).fetchall()
            missing -= {r[0] for r in rows}
        except sqlite3.Error:
            continue
        finally:
            conn.close()
    return [p for p in ids if p in missing]


'''

_PHANTOM_DOC_OLD = '''    """Advisory post-commit scan of summary+result for unresolvable ``t_<hex>``
    references; emits ``suspected_hallucinated_references`` in its own txn so
    the completion is already durable. Never blocks."""
'''

_PHANTOM_DOC_NEW = '''    """Advisory post-commit scan of summary+result for unresolvable ``t_<hex>``
    references; emits ``suspected_hallucinated_references`` in its own txn so
    the completion is already durable. Never blocks.

    Unresolvable means unresolvable on *every* board (``_missing_task_ids_any_board``):
    a summary that names a card living on another board is legitimate prose here,
    and flagging it costs a run — the diagnostic's recovery action reclaims a
    still-running worker."""
'''

_PHANTOM_LINE_OLD = '''    phantom_refs = [p for p in _scan_prose_for_phantom_ids(conn, scan_text) if p not in set(verified_cards)]
'''

_PHANTOM_LINE_NEW = '''    candidates = [p for p in _scan_prose_for_phantom_ids(conn, scan_text) if p not in set(verified_cards)]
    phantom_refs = _missing_task_ids_any_board(candidates) if candidates else []
'''


def _fix_board_db_paths(text: str) -> str:
    return _insert_before(
        text, "def current_board_path() -> Path:", _BOARD_DB_PATHS, what="kanban_db: _board_db_paths"
    )


def _fix_missing_any_board(text: str) -> str:
    return _insert_before(
        text, "def _inherit_notify_subs(", _MISSING_ANY_BOARD,
        what="kanban_db: _missing_task_ids_any_board",
    )


def _fix_phantom_any_board(text: str) -> str:
    text = _sub(text, _PHANTOM_DOC_OLD, _PHANTOM_DOC_NEW, count=1,
                what="kanban_db: _flag_phantom_prose_refs docstring")
    return _sub(text, _PHANTOM_LINE_OLD, _PHANTOM_LINE_NEW, count=1,
                what="kanban_db: _flag_phantom_prose_refs scan")


# ---------------------------------------------------------------------------
# kanban_db_workspace.py
# ---------------------------------------------------------------------------

_REF_HELPERS_OLD = '''def _git_branch_exists(repo_root: Path, branch_name: str) -> bool:
    try:
        result = _git(repo_root, "show-ref", "--verify", f"refs/heads/{branch_name}", timeout=30)
    except Exception:
        return False
    return result.returncode == 0
'''

_REF_HELPERS_NEW = r'''def _git_ref_exists(repo_root: Path, ref: str) -> bool:
    try:
        result = _git(repo_root, "show-ref", "--verify", "--quiet", ref, timeout=30)
    except Exception:
        return False
    return result.returncode == 0


def _git_branch_exists(repo_root: Path, branch_name: str) -> bool:
    return _git_ref_exists(repo_root, f"refs/heads/{branch_name}")


def _git_is_ancestor(repo_root: Path, ancestor: str, descendant: str) -> bool:
    try:
        result = _git(repo_root, "merge-base", "--is-ancestor", ancestor, descendant, timeout=30)
    except Exception:
        return False
    return result.returncode == 0


_BRANCH_LINE_RE = re.compile(
    r"^[ \t]*(?:[-*][ \t]*)?`?BRANCH`?:[ \t]*([A-Za-z0-9][A-Za-z0-9._/-]*)",
    re.MULTILINE | re.IGNORECASE,
)


def _branch_from_body(body: Optional[str]) -> Optional[str]:
    """Branch named by a ``BRANCH: <name>`` line in the card body, if any.

    Stage cards are created by another worker through the ``kanban_create``
    tool, which exposes no branch parameter: the job branch is written down
    only in the body, and a worker following it is a convention, not a
    guarantee (a review card that ignored it audited a 34-file-stale tree).
    """
    if not body:
        return None
    match = _BRANCH_LINE_RE.search(body)
    if match is None:
        return None
    name = match.group(1).strip().rstrip(".,;:)]}`'\"")
    if not name or name.upper() == "HEAD" or name.startswith("-"):
        return None
    return name
'''

_BASE_HELPERS = '''def _refresh_origin_ref(repo_root: Path, name: str) -> None:
    """Best-effort ``git fetch origin <name>`` so a remote-tracking ref we are
    about to branch from is the real tip. Offline, no remote, or an unknown
    ref is not an error: the caller falls back to whatever refs exist."""
    try:
        _git(repo_root, "fetch", "--quiet", "--no-tags", "origin", name, timeout=45)
    except Exception:
        pass


def _preferred_base(repo_root: Path, branch_name: str, base_branch: Optional[str]) -> Optional[str]:
    """Ref to mint a fresh branch from, or ``None`` to fall back to ``HEAD``.

    Order: the body-named job branch (```origin/<job>```, then a local
    ``<job>``), then the card's own ``origin/<branch_name>`` when it already
    exists there. Local ``<job>`` comes before ``origin/<branch_name>`` because
    a card named after another task's branch still wants the job tip.
    """
    for name in [n for n in (base_branch, branch_name) if n]:
        origin_ref = f"refs/remotes/origin/{name}"
        if _git_ref_exists(repo_root, origin_ref):
            return origin_ref
        local_ref = f"refs/heads/{name}"
        if _git_ref_exists(repo_root, local_ref):
            return local_ref
    return None


'''

_ENSURE_SIG_OLD = '''def _ensure_git_worktree(repo_root: Path, target: Path, branch_name: str) -> None:
    """Materialize ``target`` as a linked git worktree under ``repo_root``."""
'''

_ENSURE_SIG_NEW = '''def _ensure_git_worktree(
    repo_root: Path,
    target: Path,
    branch_name: str,
    base_branch: Optional[str] = None,
) -> None:
    """Materialize ``target`` as a linked git worktree under ``repo_root``.

    A branch the repo does not have locally is created from
    ``origin/<branch_name>`` (or from the card's ``BRANCH:`` job branch) rather
    than from local ``HEAD``. Minting off ``HEAD`` anchored stage-card
    worktrees at local ``master``, which can be dozens of commits behind the
    job branch: a code review then ran its whole verdict on a stale tree and
    approved it, with nothing in the run to show the tree was old (kanban
    defect behind this code path). A local ref that is strictly behind origin
    is fast-forwarded for the same reason; a *diverged* local ref is left
    untouched so unpushed commits are never discarded.
    """
'''

_MINT_OLD = '''    if _git_branch_exists(repo_root, branch_name):
        args = ["worktree", "add", str(target), branch_name]
    else:
        args = ["worktree", "add", "-b", branch_name, str(target), "HEAD"]
'''

_MINT_NEW = '''    origin_ref = f"refs/remotes/origin/{branch_name}"
    if _git_branch_exists(repo_root, branch_name):
        local_ref = f"refs/heads/{branch_name}"
        if _git_ref_exists(repo_root, origin_ref) and _git_is_ancestor(repo_root, local_ref, origin_ref):
            # Behind origin with no commits of its own: advance the ref so the
            # worktree is not minted on a stale tip. A checked-out branch
            # cannot be moved (`branch -f` fails) — `worktree add` then reports
            # the checkout collision itself.
            _git(repo_root, "branch", "-f", branch_name, origin_ref, timeout=30)
        args = ["worktree", "add", str(target), branch_name]
    else:
        if base_branch:
            _refresh_origin_ref(repo_root, base_branch)
        base = _preferred_base(repo_root, branch_name, base_branch) or "HEAD"
        args = ["worktree", "add", "-b", branch_name, str(target), base]
'''

_RAISE_OLD = '''        raise RuntimeError(
            f"git worktree add failed for {target} on branch {branch_name}: {stderr}"
        )
'''

_RAISE_NEW = '''        raise RuntimeError(
            f"git worktree add failed for {target} on branch {branch_name}: {stderr}"
        )
    if base_branch and _git_branch_exists(repo_root, branch_name):
        # Record the base actually used, so a stale-tree run is reconstructible
        # from the repo alone (`git log -1` on the worktree is only a tip).
        head = _kb._git_out(target, "rev-parse", "HEAD") or ""
        try:
            _kb._log.warning(
                "kanban: worktree %s on %s minted from %s (%s)",
                target, branch_name, base_branch, head[:7],
            )
        except Exception:
            pass
'''

_ANCHORED_OLD = '''def _anchored_worktree(repo_root: Path, task_id: str, branch_name: str) -> tuple[Path, str]:
    """Materialize the canonical ``<repo>/.worktrees/<task-id>`` worktree."""
    target = repo_root / ".worktrees" / task_id
    _ensure_git_worktree(repo_root, target, branch_name)
'''

_ANCHORED_NEW = '''def _anchored_worktree(
    repo_root: Path,
    task_id: str,
    branch_name: str,
    base_branch: Optional[str] = None,
) -> tuple[Path, str]:
    """Materialize the canonical ``<repo>/.worktrees/<task-id>`` worktree."""
    target = repo_root / ".worktrees" / task_id
    _ensure_git_worktree(repo_root, target, branch_name, base_branch)
'''

_RESOLVE_DOC_OLD = '''    launched from); with no anchor configured we fail loudly rather than guess."""
'''

_RESOLVE_DOC_NEW = '''    launched from); with no anchor configured we fail loudly rather than guess.

    When the card carries no ``branch_name`` (every stage card created through
    the ``kanban_create`` tool), the branch it names in its body — the relay's
    ``BRANCH: <job branch>`` line — becomes the *base* of the card's own
    ``wt/<task id>`` branch. The unique per-card branch keeps two concurrent
    cards off one checkout; taking the base from the body keeps the card off
    local ``master``.
    """
'''

_RESOLVE_BRANCH_LINE = '''    branch_name = (task.branch_name or "").strip() or f"wt/{task.id}"
'''


def _fix_import_re(text: str) -> str:
    return _sub(text, "import os\nimport shutil\n", "import os\nimport re\nimport shutil\n",
                count=1, what="workspace: import re")


def _fix_ref_helpers(text: str) -> str:
    return _sub(text, _REF_HELPERS_OLD, _REF_HELPERS_NEW, count=1,
                what="workspace: git ref helpers")


def _fix_ensure_signature(text: str) -> str:
    text = _sub(text, _ENSURE_SIG_OLD, _ENSURE_SIG_NEW, count=1,
                what="workspace: _ensure_git_worktree signature")
    return _insert_before(text, "def _ensure_git_worktree(", _BASE_HELPERS,
                          what="workspace: _refresh_origin_ref/_preferred_base")


def _fix_mint(text: str) -> str:
    return _sub(text, _MINT_OLD, _MINT_NEW, count=1,
                what="workspace: worktree base selection")


def _fix_raise(text: str) -> str:
    return _sub(text, _RAISE_OLD, _RAISE_NEW, count=1,
                what="workspace: worktree base log")


def _fix_anchored(text: str) -> str:
    return _sub(text, _ANCHORED_OLD, _ANCHORED_NEW, count=1,
                what="workspace: _anchored_worktree")


def _fix_resolve_body(text: str) -> str:
    text = _sub(text, _RESOLVE_DOC_OLD, _RESOLVE_DOC_NEW, count=1,
                what="workspace: _resolve_worktree_workspace docstring")
    return _insert_before(
        text, _RESOLVE_BRANCH_LINE,
        '''    base_branch = _branch_from_body(getattr(task, "body", None))\n''',
        what="workspace: base_branch from body",
    )


def _fix_call_sites(text: str) -> str:
    text = _sub(text, "return _anchored_worktree(repo_root, task.id, branch_name)",
                "return _anchored_worktree(repo_root, task.id, branch_name, base_branch)",
                count=2, what="workspace: _anchored_worktree call sites")
    text = _sub(text, "_ensure_git_worktree(fallback_root, fallback, branch_name)",
                "_ensure_git_worktree(fallback_root, fallback, branch_name, base_branch)",
                count=1, what="workspace: fallback worktree call")
    return _sub(text, "    _ensure_git_worktree(repo_root, requested, branch_name)\n",
                "    _ensure_git_worktree(repo_root, requested, branch_name, base_branch)\n",
                count=1, what="workspace: requested worktree call")


# (file, marker that proves the edit is in place, transform)
EDITS = [
    (KANBAN_DB, "def _board_db_paths() -> list[Path]:", _fix_board_db_paths),
    (KANBAN_DB, "def _missing_task_ids_any_board(", _fix_missing_any_board),
    (KANBAN_DB, "_missing_task_ids_any_board(candidates)", _fix_phantom_any_board),
    (KANBAN_WS, "\nimport re\n", _fix_import_re),
    (KANBAN_WS, "def _branch_from_body(", _fix_ref_helpers),
    (KANBAN_WS, "def _preferred_base(", _fix_ensure_signature),
    (KANBAN_WS, 'base = _preferred_base(repo_root, branch_name, base_branch) or "HEAD"', _fix_mint),
    (KANBAN_WS, "kanban: worktree %s on %s minted from %s (%s)", _fix_raise),
    (KANBAN_WS, "    _ensure_git_worktree(repo_root, target, branch_name, base_branch)\n", _fix_anchored),
    (KANBAN_WS, 'base_branch = _branch_from_body(getattr(task, "body", None))', _fix_resolve_body),
    (KANBAN_WS, "return _anchored_worktree(repo_root, task.id, branch_name, base_branch)",
     _fix_call_sites),
]


def main() -> int:
    texts: dict[str, str] = {}
    applied = skipped = 0
    for rel, marker, transform in EDITS:
        if rel not in texts:
            path = ROOT / rel
            if not path.is_file():
                raise SystemExit(f"source file missing: {path}")
            texts[rel] = path.read_text()
        current = texts[rel]
        if marker in current:
            skipped += 1
            continue
        updated = transform(current)
        if marker not in updated:
            raise SystemExit(f"edit did not take: marker {marker!r} absent after transform")
        texts[rel] = updated
        applied += 1
    for rel, text in texts.items():
        (ROOT / rel).write_text(text)
    print(f"anchor edits: {applied} applied, {skipped} already present")
    return 0


if __name__ == "__main__":
    sys.exit(main())
