#!/usr/bin/env python3
"""Generate the Godot footer from the current commit, without changing Git history."""
import argparse
import json
import os
import re
import subprocess
from datetime import datetime, timezone, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ".github/workflows/version-deploy.yml"
CORDOBA = timezone(timedelta(hours=-3))


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args], encoding="utf-8").strip()


def format_version(count):
    if count < 0:
        raise ValueError("El conteo de commits no admite números negativos")
    version = 1000 + count
    return f"{version // 1000}.{version % 1000:03d}"


def version():
    introductions = git("log", "--first-parent", "--diff-filter=A", "--format=%H",
                        "HEAD", "--", WORKFLOW).splitlines()
    if not introductions:
        return "0.1-dev"
    # Rebuilds marked [same version] still deploy with their own commit metadata.
    return format_version(int(git("rev-list", "--count", "--invert-grep", "--fixed-strings",
                                  "--grep=[skip ci]", "--grep=[same version]",
                                  f"{introductions[-1]}..HEAD")))


def author():
    login = os.getenv("CAZANDO_COMMIT_LOGIN", "")
    if re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?", login):
        return login
    match = re.fullmatch(r"(?:[0-9]+\+)?([^@]+)@users\.noreply\.github\.com",
                         git("show", "-s", "--format=%ae", "HEAD"))
    return match[1] if match else git("show", "-s", "--format=%an", "HEAD")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=ROOT / "build_info.json")
    args = parser.parse_args()
    date = datetime.fromisoformat(git("show", "-s", "--format=%cI", "HEAD"))
    data = {"version": version(), "author": author(), "commit": git("rev-parse", "HEAD"),
            "date": date.astimezone(CORDOBA).strftime("%d/%m/%Y - %H:%M hs")}
    temp = args.output.with_suffix(".tmp")
    temp.write_text(json.dumps(data, ensure_ascii=False) + "\n", encoding="utf-8")
    temp.replace(args.output)
    print(f'{data["version"]} · {data["date"]} · {data["author"]}')


if __name__ == "__main__":
    main()
