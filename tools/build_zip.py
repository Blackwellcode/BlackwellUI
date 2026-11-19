"""Build the BlackwellUI release zip: BlackwellUI/<files>, forward slashes.

Usage: python -I build_zip.py <addon_dir> <out_zip>

Positive list: only what the game loads plus the legal/readme files ship.
  - BlackwellUI.toc and every file it lists
  - the media/ folder (textures, fonts, pins), without "_"-names and archives
  - README.md, LICENSE, THIRD-PARTY-NOTICES.md
Anything else in the working folder (docs/, PROJECT_STATUS.md, .env, tools,
local notes) stays out without having to be named here. A file the TOC lists
but the folder lacks stops the build with exit code 1.
"""
import os
import sys
import zipfile

TOC_NAME = "BlackwellUI.toc"
MEDIA_DIR = "media"
EXTRA_FILES = ("README.md", "LICENSE", "THIRD-PARTY-NOTICES.md")
EXCLUDE_SUFFIXES = (".zip",)
EXCLUDE_MEDIA_DIRS = {"screenshots"}  # README images, not loaded by the game


def toc_entries(toc_path):
    """File entries of a TOC: non-empty lines that are not ## tags or # comments."""
    entries = []
    with open(toc_path, encoding="utf-8-sig") as fh:
        for line in fh:
            name = line.strip()
            if not name or name.startswith("#"):
                continue
            entries.append(name.replace("\\", "/"))
    return entries


def media_files(root):
    """Relative paths of every shippable file below media/."""
    found = []
    base = os.path.join(root, MEDIA_DIR)
    for dp, dirs, files in os.walk(base):
        dirs[:] = sorted(d for d in dirs if not d.startswith("_") and d not in EXCLUDE_MEDIA_DIRS)
        for fn in sorted(files):
            if fn.startswith("_") or fn.lower().endswith(EXCLUDE_SUFFIXES):
                continue
            rel = os.path.relpath(os.path.join(dp, fn), root)
            found.append(rel.replace(os.sep, "/"))
    return found


def collect(root):
    """Ordered, de-duplicated list of relative paths for the release."""
    paths = [TOC_NAME] + toc_entries(os.path.join(root, TOC_NAME))
    paths += [f for f in EXTRA_FILES if os.path.isfile(os.path.join(root, f))]
    paths += media_files(root)
    seen = set()
    ordered = []
    for p in paths:
        key = p.lower()
        if key not in seen:
            seen.add(key)
            ordered.append(p)
    return ordered


def main():
    if len(sys.argv) != 3:
        print("usage: python -I build_zip.py <addon_dir> <out_zip>", file=sys.stderr)
        return 2
    root, out = sys.argv[1], sys.argv[2]
    if not os.path.isfile(os.path.join(root, TOC_NAME)):
        print(f"error: {TOC_NAME} not found in {root}", file=sys.stderr)
        return 1

    paths = collect(root)
    missing = [p for p in paths if not os.path.isfile(os.path.join(root, p))]
    if missing:
        for p in missing:
            print(f"error: listed in {TOC_NAME} but missing: {p}", file=sys.stderr)
        return 1

    dirs_written = set()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for p in paths:
            parts = p.split("/")[:-1]
            for i in range(len(parts) + 1):
                d = "/".join(["BlackwellUI"] + parts[:i]) + "/"
                if d not in dirs_written:
                    z.writestr(d, "")
                    dirs_written.add(d)
            z.write(os.path.join(root, p), "BlackwellUI/" + p)
    print(f"{len(paths)} files -> {out} ({os.path.getsize(out)} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
