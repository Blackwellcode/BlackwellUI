#!/usr/bin/env bash
# Test gate for BlackwellUI. Every step must pass before a commit is merged
# into main (and before main goes to the live worktree).
#   1. luac -p over every tracked .lua file (syntax)
#   2. tools/lua50scan.py (constructs that Lua 5.0 / the 1.12 API lack)
#   3. toc_check.py of the domain-wow-dev skill, when installed (TOC references)
#   4. tools/l10n_tool.py catalog + check (13 locales complete, placeholders)
#   5. tools/harness.lua (core: SavedVariables, stock state, ticker, locales)
#   6. tools/harness_modules.lua (all TOC files, event-driven module paths)
#   7. /bw commands in README.md and Options.lua match the slash handler
#   8. release zip contains neither "Pierre" nor "Ellesmere" (case-insensitive)
# Needs lua/luac (5.4 runs the 5.0 code through polyfills) and python.
# Usage: bash tools/check.sh
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
WORK="$ROOT/_work/check"
mkdir -p "$WORK"
FAILED=0
step() { printf '\n== %s\n' "$1"; }
result() {
    if [ "$1" -eq 0 ]; then echo "-> OK"; else echo "-> FEHLER (Exit $1)"; FAILED=1; fi
}

step "luac -p"
BAD=0
COUNT=0
while IFS= read -r f; do
    COUNT=$((COUNT + 1))
    luac -p "$f" || BAD=1
done < <(git ls-files '*.lua')
echo "$COUNT Dateien"
result $BAD

step "lua50scan"
python -I tools/lua50scan.py . | tail -n 5
result "${PIPESTATUS[0]}"

TOC_CHECK="$HOME/.claude/skills/domain-wow-dev/scripts/toc_check.py"
step "toc_check"
if [ -f "$TOC_CHECK" ]; then
    python -I "$TOC_CHECK" . | tail -n 6
    result "${PIPESTATUS[0]}"
else
    echo "toc_check.py nicht installiert, Schritt übersprungen"
fi

step "l10n"
python -I tools/l10n_tool.py catalog . "$WORK/l10n-keys.txt" && python -I tools/l10n_tool.py check . "$WORK/l10n-keys.txt" | tail -n 2
result "${PIPESTATUS[0]}"

step "harness (Core)"
lua tools/harness.lua Core.lua
result $?

step "harness (Module)"
lua tools/harness_modules.lua .
result $?

step "slash commands"
python -I - Options.lua README.md <<'PY'
import re, sys

with open(sys.argv[1], encoding="utf-8") as fh:
    opt = fh.read()
with open(sys.argv[2], encoding="utf-8") as fh:
    readme = fh.read()

m = re.search(r"local function HandleSlashCmd\(msg\)(.*?)\nend\b", opt, re.S)
if not m:
    print("error: HandleSlashCmd not found in Options.lua")
    sys.exit(1)
body = m.group(1)

handler = set()
groups = []
for line in body.splitlines():
    s = line.strip()
    if s.startswith("if ") or s.startswith("elseif "):
        cmds = re.findall(r'cmd\s*==\s*"([a-z]+)"', s)
        for p in re.findall(r'string\.find\(\s*cmd\s*,\s*"\^([a-z]+)', s):
            if p not in cmds:
                cmds.append(p)
        if cmds:
            handler.update(cmds)
            groups.append(cmds)

hm = re.search(r'L\["Commands:\s*([^"]+)"\]', body)
if not hm:
    print("error: /bw help string not found in Options.lua")
    sys.exit(1)
help_cmds = set(re.findall(r"/bw\s+([a-z]+)\b", hm.group(1)))

rm = re.search(r"## Commands\b(.*?)(?:\n## |\Z)", readme, re.S)
if not rm:
    print("error: ## Commands section not found in README.md")
    sys.exit(1)
readme_cmds = set()
for line in rm.group(1).splitlines():
    if line.lstrip().startswith("|"):
        first_col = line.split("|", 2)[1]
        readme_cmds.update(re.findall(r"/bw\s+([a-z]+)\b", first_col))

ok = True
for label, found in (("Options.lua /bw help", help_cmds), ("README.md", readme_cmds)):
    unknown = sorted(found - handler)
    if unknown:
        print(f"error: unknown commands in {label}: {', '.join(unknown)}")
        ok = False
    for grp in groups:
        if not any(c in found for c in grp):
            print(f"error: {label} missing handler branch: {' / '.join(grp)}")
            ok = False

if sorted(help_cmds) != sorted(readme_cmds):
    print("error: mismatch between /bw help and README.md:")
    print("  only in help:  ", sorted(help_cmds - readme_cmds))
    print("  only in README:", sorted(readme_cmds - help_cmds))
    ok = False

if not ok:
    sys.exit(1)
print(f"commands ok ({len(help_cmds)} commands matched)")
PY
result $?

step "release zip"
ZIP="$WORK/BlackwellUI.zip"
python -I tools/build_zip.py . "$ZIP" && python -I - "$ZIP" <<'PY'
import sys, zipfile
forbidden = (b"pierre", b"ellesmere")
# Tight exception: "Forme de pierre" in AbilityNames.lua is the French
# translation of "Stoneform"; "pierre" there means stone, not a personal name.
allowed_by_file = {
    "AbilityNames.lua": (b"Forme de pierre",),
}
hits = []
with zipfile.ZipFile(sys.argv[1], "r") as z:
    for info in z.infolist():
        name_low = info.filename.lower().encode("utf-8", errors="ignore")
        for word in forbidden:
            if word in name_low:
                hits.append(f"name:{info.filename}:{word.decode()}")
        if info.is_dir():
            continue
        data = z.read(info.filename)
        base = info.filename.replace("\\", "/").rsplit("/", 1)[-1]
        for phrase in allowed_by_file.get(base, ()):
            data = data.replace(phrase, b"")
        data = data.lower()
        for word in forbidden:
            if word in data:
                hits.append(f"content:{info.filename}:{word.decode()}")
if hits:
    for h in hits:
        print("FORBIDDEN:", h)
    sys.exit(1)
print("zip clean (no forbidden names)")
PY
result $?

echo
if [ "$FAILED" -eq 0 ]; then echo "GATE: OK"; else echo "GATE: FEHLER"; fi
exit $FAILED
