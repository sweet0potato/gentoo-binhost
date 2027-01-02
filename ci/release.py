#!/usr/bin/env python3
"""Publish package files to Pages or to a GitHub release; delete old releases."""
import json, os, pathlib, re, subprocess, sys, time, urllib.request
from datetime import datetime

REPO = os.environ["GITHUB_REPOSITORY"]
PREFIX = "binhost-"
MiB = 1024 * 1024


def gh(*args, tries=1):
    for attempt in range(1, tries + 1):
        p = subprocess.run(["gh", *args, "-R", REPO], capture_output=True, text=True)
        if p.returncode == 0:
            return p.stdout
        print(f"::warning::gh {args[0]} {args[1]} failed: {p.stderr.strip()}")
        if attempt < tries:
            time.sleep(15 * attempt)
    sys.exit(f"::error::gh {args[0]} {args[1]} failed")


def mode():
    m = pathlib.Path("ci/publish-mode").read_text().strip()
    if m not in ("auto", "pages", "releases"):
        sys.exit(f"::error::Unknown publish mode: {m}")
    return m


def release_tag(index):
    """The release an index points at, or None if it serves files itself."""
    header = index.split("\n\n")[0]
    m = re.search(r"^URI: .*/releases/download/([^/\n]+)$", header, re.M)
    return m[1] if m else None


def live_tag():
    owner, name = REPO.split("/")
    url = os.environ.get("PAGES_URL", f"https://{owner.lower()}.github.io/{name}/")
    try:
        with urllib.request.urlopen(url + "Packages", timeout=30) as r:
            return release_tag(r.read().decode())
    except OSError:
        return None


def publish(site):
    site = pathlib.Path(site)
    pkgs = sorted(site.rglob("*.gpkg.tar"))
    size = sum(p.stat().st_size for p in pkgs)
    m = mode()
    previous = live_tag()   # still in use until the deploy, so cleanup keeps it
    pathlib.Path(".previous-release").write_text(previous or "")
    releases = m == "releases" or (m == "auto" and (
        size > 900 * MiB or (size >= 700 * MiB and previous is not None)))
    print(f"::notice::{len(pkgs)} packages, {size // MiB} MiB, mode {m}: "
          f"{'Releases' if releases else 'Pages'}")
    if not releases:
        if size > 1000 * 1000 * 1000:
            sys.exit("::error::Over the 1 GB Pages limit; use mode auto or releases")
        return
    if not pkgs:
        return

    # flat, safe, unique names: GitHub renames some special characters
    names = {}
    for p in pkgs:
        rel = p.relative_to(site)
        flat = re.sub(r"[^A-Za-z0-9._-]", "_", f"{rel.parts[0]}__{p.name}")
        if flat in names.values():
            sys.exit(f"::error::Two packages would share the name {flat}")
        if p.stat().st_size >= 2048 * MiB:
            sys.exit(f"::error::{rel} is too big for a release (2 GiB)")
        names[rel.as_posix()] = flat
    if len(names) > 1000:
        sys.exit("::error::More than 1000 packages; one release cannot hold them")

    tag = f"{PREFIX}{os.environ['GITHUB_RUN_ID']}-{os.environ.get('GITHUB_RUN_ATTEMPT', '1')}"

    # rewrite the index before uploading, so a bad index uploads nothing
    blocks = (site / "Packages").read_text().rstrip("\n").split("\n\n")
    header = [l for l in blocks[0].split("\n") if not l.startswith("URI: ")]
    header.append(f"URI: https://github.com/{REPO}/releases/download/{tag}")
    blocks[0] = "\n".join(header)
    for i, block in enumerate(blocks[1:], 1):
        lines = block.split("\n")
        at = [n for n, l in enumerate(lines) if l.startswith("PATH: ")]
        if not at or lines[at[0]][6:] not in names:
            sys.exit(f"::error::Index entry without a known file:\n{block}")
        lines[at[0]] = "PATH: " + names[lines[at[0]][6:]]
        blocks[i] = "\n".join(lines)

    stage = site.parent / "release-files"
    stage.mkdir(exist_ok=True)
    staged = []
    for rel, flat in names.items():
        (site / rel).rename(stage / flat)
        staged.append(str(stage / flat))

    gh("release", "create", tag, "--draft", "--title", tag,
       "--notes", "Binary packages. Deleted automatically when old.")
    for i in range(0, len(staged), 50):
        gh("release", "upload", tag, *staged[i:i + 50], "--clobber", tries=3)
    got = {a["name"] for a in json.loads(gh("release", "view", tag, "--json", "assets"))["assets"]}
    if got != set(names.values()):
        sys.exit(f"::error::Uploaded names differ: {sorted(set(names.values()) - got)}")
    gh("release", "edit", tag, "--draft=false", "--latest=false")

    (site / "Packages").write_text("\n\n".join(blocks) + "\n\n")
    (site / "Packages.gz").unlink(missing_ok=True)
    for d in sorted(site.rglob("*"), reverse=True):
        if d.is_dir() and not any(d.iterdir()):
            d.rmdir()


def cleanup():
    rels = json.loads(gh("release", "list", "--limit", "100",
                         "--json", "tagName,isDraft,publishedAt"))
    ours = sorted((r for r in rels if r["tagName"].startswith(PREFIX)),
                  key=lambda r: r["publishedAt"] or "", reverse=True)
    published = [r for r in ours if not r["isDraft"]]
    deleting = bool(os.environ.get("DELETE"))
    index = pathlib.Path("site/Packages")
    current = release_tag(index.read_text()) if index.exists() else None
    saved = pathlib.Path(".previous-release")
    previous = saved.read_text() if saved.exists() else ""
    keep = {current}
    if not deleting:
        keep.add(previous)
        if current and not previous:    # live index unreadable: keep the newest 2
            keep.update(r["tagName"] for r in published[:2])
    old = [r for r in published if r["tagName"] not in keep]
    if not current and not deleting:    # on Pages: wait 2 days
        limit = time.time() - 2 * 86400
        old = [r for r in old
               if datetime.fromisoformat(r["publishedAt"].replace("Z", "+00:00")).timestamp() < limit]
    for r in old + [r for r in ours if r["isDraft"]]:
        tag = r["tagName"]
        # a draft has no tag to remove
        gh("release", "delete", tag, "--yes", *([] if r["isDraft"] else ["--cleanup-tag"]))
        print(f"Deleted release {tag}")


if __name__ == "__main__":
    if sys.argv[1] == "publish":
        publish(sys.argv[2])
    else:
        cleanup()
