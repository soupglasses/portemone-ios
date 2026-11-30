#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
# SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
set -euo pipefail
cd "$(dirname "$0")/.."

results=$(find build -maxdepth 1 -name 'Portemone-*.xcresult' | sort | tail -n 1)
if [[ -z "$results" ]]; then
    echo 'Run "mise run update-screenshots" first.' >&2
    exit 1
fi
attachments=$(mktemp -d)
trap 'rm -rf "$attachments"' EXIT
xcrun xcresulttool export attachments --path "$results" --output-path "$attachments"
python3 - "$attachments" docs/assets/screenshots <<'PY'
import json
import pathlib
import re
import shutil
import sys

source, target = map(pathlib.Path, sys.argv[1:])
names = {view: target / f"{view}.png" for view in ("wallet", "card", "lock-screen")}
missing = set(names)
target.mkdir(parents=True, exist_ok=True)
for test in json.loads((source / "manifest.json").read_text()):
    for attachment in test["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}\.png$", "", attachment["suggestedHumanReadableName"])
        if name not in names:
            continue
        shutil.copy(source / attachment["exportedFileName"], names[name])
        missing.discard(name)
if missing:
    sys.exit(f"Missing from the test results: {', '.join(sorted(missing))}")
PY
# Twice the width that the README shows them at.
sips --resampleWidth 480 docs/assets/screenshots/*.png >/dev/null
