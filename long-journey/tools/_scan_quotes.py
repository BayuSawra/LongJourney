#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OPEN = "\u201c"
CLOSE = "\u201d"
SOPEN = "\u2018"
SCLOSE = "\u2019"

SCAN = [
    ROOT / "timelines",
    ROOT / "localization" / "zh_CN.po",
    ROOT / "lore",
]


def iter_files():
    files = []
    for item in SCAN:
        if item.is_file():
            files.append(item)
        elif item.is_dir():
            files.extend(p for p in item.rglob("*") if p.is_file() and p.suffix.lower() in {".dtl", ".po", ".md"})
    return sorted(files)


def pairing_issues(text: str) -> list[str]:
    problems = []
    depth = 0
    for index, ch in enumerate(text):
        if ch == OPEN:
            depth += 1
        elif ch == CLOSE:
            depth -= 1
            if depth < 0:
                problems.append(f"closing-before-opening@{index}")
                break
    if depth != 0:
        problems.append(f"unbalanced_double depth={depth}")

    sdepth = 0
    for index, ch in enumerate(text):
        if ch == SOPEN:
            sdepth += 1
        elif ch == SCLOSE:
            sdepth -= 1
            if sdepth < 0:
                problems.append(f"single-closing-before-opening@{index}")
                break
    if sdepth != 0:
        problems.append(f"unbalanced_single depth={sdepth}")
    return problems


def dialogue_ascii_quotes(path: Path, line: str) -> bool:
    if path.suffix != ".dtl":
        return False
    stripped = line.strip()
    if stripped.startswith("[") or stripped.startswith("audio ") or stripped.startswith("jump "):
        return False
    if '"' not in line:
        return False
    # Ignore engine/resource syntax; flag leftover ASCII quotes in story text.
    if "res://" in line or "alt_text=" in line or "text_input" in line:
        return False
    return True


def main() -> None:
    issue_count = 0
    for path in iter_files():
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(ROOT).as_posix()
        for number, line in enumerate(text.splitlines(), 1):
            problems = pairing_issues(line)
            extra = ["ascii_quote"] if dialogue_ascii_quotes(path, line) else []
            if problems or extra:
                issue_count += 1
                print(f"{rel}:{number}: {', '.join(problems + extra)}")
                print(line)
                print("---")
        # Whole-file pairing for PO msgstr values that contain escaped newlines.
        if path.suffix == ".po":
            problems = pairing_issues(text)
            if problems:
                issue_count += 1
                print(f"{rel}: FILE {', '.join(problems)}")
    print(f"TOTAL {issue_count}")


if __name__ == "__main__":
    main()
