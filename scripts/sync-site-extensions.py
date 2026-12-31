#!/usr/bin/env python3
"""Copies the live extension catalog into site/data/extensions.json, with permissions in plain words.

Run it before a site update. The wording follows ExtPermissions.describe in src/extension_permissions.blood.
"""
import json
import urllib.request
from pathlib import Path

CATALOG = "https://raw.githubusercontent.com/xchrisbailey/heme-extensions/main/extensions.json"
OUT = Path(__file__).resolve().parent.parent / "site/data/extensions.json"
KEPT = ("id", "name", "description", "category", "runtime", "requirements", "commands")
LABELS = {
    "read": ("Read", "path"),
    "write": ("Read and change", "path"),
    "http": ("Contact", "site"),
    "run": ("Run", "program"),
    "terminal": ("Run in your terminal, without limits", "program"),
    "launch": ("Open", "app"),
    "env": ("See environment variables", "name"),
}


def values_text(values, noun):
    out = [v.replace("$env:", "$", 1) for v in values if not v.startswith("$setting:")]
    if noun == "app":
        out = [f"{v} links" if v.endswith(":") else v for v in out]
    for value in values:
        if value.startswith("$setting:"):
            text = f"any {noun} you set as {value[9:]}"
            out.append(f"or {text}" if out else text)
    return ", ".join(out)


def access(permissions):
    # A permission this script does not know must stop the update, not go missing from the page.
    unknown = set(permissions) - set(LABELS) - {"network", "calendar", "full_access"}
    if unknown:
        raise SystemExit(f"unknown permissions: {', '.join(sorted(unknown))}")
    if "full_access" in permissions:
        return {"level": "full", "reason": permissions["full_access"], "items": []}
    items = [
        {"label": label, "text": values_text(permissions[key], noun)}
        for key, (label, noun) in LABELS.items()
        if permissions.get(key)
    ]
    if permissions.get("calendar"):
        items.append({"label": "See your calendar events", "text": "read only"})
    if permissions.get("network"):
        items.append({"label": "Use the network", "text": "any site"})
    return {"level": "limited" if items else "none", "reason": "", "items": items}


def main():
    with urllib.request.urlopen(CATALOG, timeout=30) as reply:
        catalog = json.load(reply)
    data = {
        "repo": catalog["repo"],
        "repo_url": catalog["repo_url"],
        "install_script_url": CATALOG.replace("extensions.json", "install.sh"),
        "extensions": [{**{k: e[k] for k in KEPT}, "access": access(e["permissions"])} for e in catalog["extensions"]],
    }
    OUT.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    print(f"{len(data['extensions'])} extensions written to {OUT}")


main()