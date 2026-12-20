#!/usr/bin/env python3
"""Print the newest released version of every package, as JSON.

Looks at each app repo's tags (v1.2.3, or plugin-v1.2.3 for the plugin).
Set GH_TOKEN (or GITHUB_TOKEN) to avoid GitHub's rate limit."""
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

CONF = json.loads((Path(__file__).resolve().parent.parent / "apps.json").read_text())
TOKEN = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")


def tags(repo):
    out, page = [], 1
    while True:
        req = urllib.request.Request(
            f"https://api.github.com/repos/anotherwildo/{repo}/tags?per_page=100&page={page}",
            headers={"Accept": "application/vnd.github+json",
                     **({"Authorization": f"Bearer {TOKEN}"} if TOKEN else {})})
        batch = json.load(urllib.request.urlopen(req, timeout=30))
        out += [t["name"] for t in batch]
        if len(batch) < 100:
            return out
        page += 1


def newest(repo, prefix):
    found = []
    for t in tags(repo):
        m = re.fullmatch(re.escape(prefix) + r"(\d+)\.(\d+)\.(\d+)", t)
        if m:
            found.append(tuple(int(x) for x in m.groups()))
    if not found:
        sys.exit(f"no {prefix}X.Y.Z tag in {repo}")
    return ".".join(map(str, max(found)))


cache = {}
result = {}
for a in CONF["apps"] + [CONF["plugin"]] + CONF.get("rust", []):
    key = (a["repo"], a["tag_prefix"])
    if key not in cache:
        cache[key] = newest(*key)
    result[a["name"]] = cache[key]
if "suite" in CONF:
    # the suite has no repository of its own: it follows a member's version
    result[CONF["suite"]["name"]] = result[CONF["suite"]["version_from"]]
for lib in CONF["pylibs"]:
    result[lib["name"]] = lib["version"]
json.dump(result, sys.stdout, indent=1, sort_keys=True)
print()
