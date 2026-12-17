#!/usr/bin/env python3
"""Writes the AltStore source (apps.json) that AltStore, SideStore, Feather and other sideloaders read.

Every published release with an unsigned IPA becomes one version, newest first, so adding the source
once keeps the app up to date. The release workflow uploads the file to each release; the source's
address is the latest release's copy:

    https://github.com/<owner>/<repo>/releases/latest/download/apps.json

Usage: altstore_source.py <releases.json> <app.ipa> <output.json>
  releases.json  the repository's releases, as GitHub's API lists them
  app.ipa        the IPA just built, read for its bundle ID, minimum iOS and permissions
Reads GITHUB_REPOSITORY (owner/repo) for the addresses; defaults to Shojoian/Nobu.
"""
import json
import os
import plistlib
import re
import sys
import zipfile

ASSET = re.compile(r"^Nobuyomi-(?P<version>\d+\.\d+\.\d+)-(?P<build>\d+)-unsigned\.ipa$")
TAG = re.compile(r"^v(\d+\.\d+\.\d+)$")
DESCRIPTION = (
    "Anime, manga and novels in one native iOS app, with the extensions you add. Nobuyomi comes with "
    "no extensions, no repositories and no content: you add the repositories you choose, in the formats "
    "Mihon and Aniyomi use or in JavaScript and TypeScript formats, or put your own files on the device."
)


def app_info(ipa_path):
    """The built app's Info.plist."""
    with zipfile.ZipFile(ipa_path) as ipa:
        name = next(
            n for n in ipa.namelist()
            if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", n)
        )
        return plistlib.loads(ipa.read(name))


def release_notes(body):
    """The release's "What's new" section, without the build line under it."""
    text = (body or "").split("\n---", 1)[0]
    text = re.sub(r"^## What's new\s*", "", text.strip())
    # Sideloaders show plain text: headings lose their marks, list items become bullets.
    text = re.sub(r"^#+\s*", "", text, flags=re.M)
    text = re.sub(r"^[*-]\s+", "• ", text, flags=re.M)
    text = re.sub(r"\*\*(.+?)\*\*|`(.+?)`", lambda m: m.group(1) or m.group(2), text)
    return text.strip()


def versions(releases):
    found = []
    for release in releases:
        if release.get("draft") or release.get("prerelease"):
            continue
        if not TAG.match(release.get("tag_name", "")):
            continue
        for asset in release.get("assets", []):
            match = ASSET.match(asset.get("name", ""))
            if not match:
                continue
            found.append({
                "version": match["version"],
                "buildVersion": match["build"],
                "date": release.get("published_at") or release.get("created_at"),
                "localizedDescription": release_notes(release.get("body")),
                "downloadURL": asset["browser_download_url"],
                "size": asset["size"],
            })
            break

    def key(v):
        return tuple(int(p) for p in v["version"].split(".")), int(v["buildVersion"])

    return sorted(found, key=key, reverse=True)


def source(releases, info, repository):
    owner = repository.split("/")[0]
    site = f"https://github.com/{repository}"
    icon = f"https://raw.githubusercontent.com/{repository}/main/Nobuyomi/Assets.xcassets/AppIcon.appiconset/app.png"
    entries = versions(releases)
    if not entries:
        sys.exit("no published release has an unsigned IPA")
    minimum = str(info.get("MinimumOSVersion", "17.0"))
    for entry in entries:
        entry["minOSVersion"] = minimum
    privacy = {
        key: value for key, value in sorted(info.items())
        if key.startswith("NS") and key.endswith("UsageDescription") and isinstance(value, str)
    }
    return {
        "name": "Nobuyomi",
        "identifier": info["CFBundleIdentifier"] + ".source",
        "subtitle": "Anime, manga and novels in one app.",
        "description": DESCRIPTION,
        "iconURL": icon,
        "website": site,
        "sourceURL": f"{site}/releases/latest/download/apps.json",
        "tintColor": "#0E6EBD",
        "apps": [{
            "name": "Nobuyomi",
            "bundleIdentifier": info["CFBundleIdentifier"],
            "developerName": owner,
            "subtitle": "Anime, manga and novels in one app.",
            "localizedDescription": DESCRIPTION,
            "iconURL": icon,
            "tintColor": "#0E6EBD",
            "category": "entertainment",
            "screenshots": [],
            "versions": entries,
            # Older sideloaders read the newest version from these.
            "version": entries[0]["version"],
            "versionDate": entries[0]["date"],
            "versionDescription": entries[0]["localizedDescription"],
            "downloadURL": entries[0]["downloadURL"],
            "size": entries[0]["size"],
            "appPermissions": {"entitlements": [], "privacy": privacy},
        }],
        "news": [],
    }


def main(argv):
    if len(argv) != 4:
        sys.exit(__doc__)
    with open(argv[1], encoding="utf-8") as file:
        releases = json.load(file)
    repository = os.environ.get("GITHUB_REPOSITORY") or "Shojoian/Nobu"
    result = source(releases, app_info(argv[2]), repository)
    with open(argv[3], "w", encoding="utf-8") as file:
        json.dump(result, file, indent=2, ensure_ascii=False)
        file.write("\n")
    newest = result["apps"][0]["versions"][0]
    print(f"apps.json: {len(result['apps'][0]['versions'])} versions, newest {newest['version']} ({newest['buildVersion']})")


if __name__ == "__main__":
    main(sys.argv)
