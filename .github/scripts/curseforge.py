"""Build and publish the Worc add-on from committed Git trees."""

import argparse
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile


REPOSITORY = "Eluskie/Worc"
BASELINE_REVISION = "a204a01bfe4d8f5c0d4445d65907694aa4ea637d"
BASELINE_VERSION = (1, 3, 0)
TAG = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", re.ASCII)
TOC = "Wurk/Wurk.toc"
INTERFACE_VERSIONS = {b"16001": "1.60.1"}
UPLOAD_URL = "https://wow.curseforge.com/api/projects/1912313/upload-file"


def git(*args):
    return subprocess.check_output(["git", *args])


def release_target():
    if os.environ.get("GITHUB_REPOSITORY") != REPOSITORY:
        raise ValueError(f"Expected repository {REPOSITORY}.")
    event = os.environ.get("GITHUB_EVENT_NAME")
    ref = os.environ.get("GITHUB_REF", "")
    head = git("rev-parse", "HEAD").strip()
    if ref == "refs/heads/main" and event in {"push", "workflow_dispatch"}:
        return head.decode(), None

    match = TAG.fullmatch(ref.removeprefix("refs/tags/"))
    if event != "push" or not ref.startswith("refs/tags/") or not match:
        raise ValueError("Expected main preview or a pushed vX.Y.Z tag.")
    if git("rev-parse", f"{ref}^{{commit}}").strip() != head:
        raise ValueError("Checked-out commit does not match the release tag.")
    if subprocess.run(
        ["git", "merge-base", "--is-ancestor", "HEAD", "refs/remotes/origin/main"],
        check=False,
    ).returncode != 0:
        raise ValueError("Release tag must point to a commit on origin/main.")
    return head.decode(), tuple(map(int, match.groups()))


def previous_release(head, version):
    if subprocess.run(
        ["git", "merge-base", "--is-ancestor", BASELINE_REVISION, head],
        check=False,
    ).returncode != 0:
        raise ValueError("The package commit must include the 1.3.0 release baseline.")
    candidates = [(BASELINE_VERSION, BASELINE_REVISION)]
    tags = git("tag", "--merged", head, "--list", "v*").decode().splitlines()
    for tag in tags:
        match = TAG.fullmatch(tag)
        if match:
            candidate = tuple(map(int, match.groups()))
            if candidate > BASELINE_VERSION and candidate != version:
                candidates.append((candidate, tag))
    previous_version, previous_ref = max(candidates)
    if version is not None and version <= previous_version:
        previous = ".".join(map(str, previous_version))
        raise ValueError(f"Release version must be higher than {previous}.")
    return previous_version, previous_ref


def addon_files(head):
    files = {}
    entries = git("ls-tree", "-r", "-z", head, "--", "Wurk/").split(b"\0")
    for entry in filter(None, entries):
        info, raw_name = entry.split(b"\t", 1)
        mode, kind, object_id = info.decode().split()
        name = raw_name.decode()
        if kind != "blob" or mode not in {"100644", "100755"}:
            raise ValueError(f"Unsupported Git entry in add-on: {name}")
        if "\\" in name or any(ord(char) < 32 for char in name):
            raise ValueError(f"Invalid add-on path: {name!r}")
        files[name] = git("cat-file", "blob", object_id)
    if len({name.casefold() for name in files}) != len(files):
        raise ValueError("Add-on paths must be unique on case-insensitive systems.")
    return files


def toc_field(toc, field):
    pattern = rb"(?m)^(## " + field + rb":[ \t]*)([^\r\n]*?)([ \t]*)(?=\r?$)"
    matches = list(re.finditer(pattern, toc))
    if len(matches) != 1 or not matches[0].group(2):
        raise ValueError(f"Expected one non-empty {field.decode()} field in {TOC}.")
    return matches[0]


def validate_manifest(files, version):
    if TOC not in files:
        raise ValueError(f"Missing {TOC}.")
    toc = files[TOC]
    interface = toc_field(toc, b"Interface").group(2)
    if interface not in INTERFACE_VERSIONS:
        raise ValueError(f"Unmapped Forever interface: {interface!r}.")
    icon = toc_field(toc, b"IconTexture").group(2).decode().replace("\\", "/")
    if not icon.startswith("Interface/AddOns/Wurk/"):
        raise ValueError("TOC icon must point inside Interface/AddOns/Wurk/.")
    icon_path = icon.removeprefix("Interface/AddOns/")
    icon_files = (icon_path,) if PurePosixPath(icon_path).suffix else (
        f"{icon_path}.tga", f"{icon_path}.blp"
    )
    if not any(files.get(candidate) for candidate in icon_files):
        raise ValueError(f"TOC icon is missing or empty: {icon_path}")
    for line in toc.decode("utf-8-sig").splitlines():
        entry = line.strip()
        if entry and not entry.startswith("#"):
            path = "Wurk/" + entry.replace("\\", "/")
            if path not in files:
                raise ValueError(f"TOC references a missing file: {path}")
    version_field = toc_field(toc, b"Version")
    if version is not None:
        start, end = version_field.span(2)
        files[TOC] = toc[:start] + version.encode() + toc[end:]
    return INTERFACE_VERSIONS[interface]


def release_details():
    head, tagged_version = release_target()
    previous_version, previous_ref = previous_release(head, tagged_version)
    version = ".".join(map(str, tagged_version or previous_version))
    preview = tagged_version is None
    files = addon_files(head)
    game_version = validate_manifest(files, None if preview else version)

    has_changes = bool(git("diff", "--name-only", previous_ref, head, "--", "Wurk/"))
    if not has_changes and not preview:
        raise ValueError(f"No committed Wurk/ changes since {previous_ref}.")
    subjects = git(
        "log", "--format=- %s", f"{previous_ref}..{head}", "--", "Wurk/"
    ).decode(errors="replace").strip()
    changelog = subjects if has_changes and subjects else (
        "Committed Wurk/ changes." if has_changes else "No Wurk/ changes since the previous release."
    )
    label = version + ("-preview" if preview else "")
    metadata = {
        "gameVersionNames": [game_version],
        "changelog": changelog,
        "changelogType": "text",
        "displayName": f"Worc {label}",
        "releaseType": "release",
    }
    return f"Worc-{label}.zip", files, metadata, preview


def verify_archive(archive_path, files):
    with ZipFile(archive_path) as archive:
        if archive.namelist() != list(files) or any(
            archive.read(name) != data for name, data in files.items()
        ):
            raise ValueError("ZIP contents differ from the staged add-on.")


def build(output, archive_name, files, metadata, preview):
    output.mkdir(parents=True, exist_ok=True)
    archive_path = output / archive_name
    with ZipFile(archive_path, "w", compression=ZIP_DEFLATED) as archive:
        for name, data in files.items():
            archive.writestr(name, data)
    verify_archive(archive_path, files)
    (output / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    (output / "changelog.txt").write_text(metadata["changelog"] + "\n", encoding="utf-8")
    print(f"Verified {archive_name} with {len(files)} files.")

    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with Path(summary).open("a", encoding="utf-8") as report:
            title = "CurseForge dry run" if preview else "CurseForge release package"
            report.write(f"## {title}\n\n")
            report.write(f"**{archive_name}** · Forever {metadata['gameVersionNames'][0]}\n\n")
            report.write(f"### Release notes\n\n{metadata['changelog']}\n\n")
            report.write("<details><summary>Packaged files</summary>\n\n")
            report.write("".join(f"- `{path}`\n" for path in files))
            report.write("\n</details>\n")


def upload(archive, metadata_path, token):
    if "\r" in token or "\n" in token:
        raise ValueError("Invalid CurseForge API token.")
    response = subprocess.run(
        [
            "curl", "--disable", "--silent", "--show-error", "--proto", "=https",
            "--connect-timeout", "15", "--max-time", "120",
            "--header", "@-",
            "--form", f"metadata=<{metadata_path};type=application/json",
            "--form", f"file=@{archive};type=application/zip",
            "--write-out", "\n%{http_code}", UPLOAD_URL,
        ],
        input=f"X-Api-Token: {token}\n",
        capture_output=True,
        text=True,
        check=False,
    )
    if response.returncode:
        raise ValueError(f"CurseForge upload transport failed (curl exit {response.returncode}).")
    body, _, status = response.stdout.rpartition("\n")
    if status not in {"200", "201"}:
        raise ValueError(f"CurseForge upload failed (HTTP {status}).")
    try:
        file_id = json.loads(body)["id"]
    except (ValueError, KeyError, TypeError):
        raise ValueError("CurseForge returned success without a file ID.") from None
    if type(file_id) is not int or file_id <= 0:
        raise ValueError("CurseForge returned an invalid file ID.")
    print(f"CurseForge accepted the upload as file {file_id}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["build", "publish"])
    parser.add_argument("--output", type=Path, default=Path("dist"))
    args = parser.parse_args()
    try:
        archive_name, files, metadata, preview = release_details()
        if args.command == "build":
            build(args.output, archive_name, files, metadata, preview)
        else:
            if preview:
                raise ValueError("Publishing requires a pushed vX.Y.Z tag.")
            token = os.environ.pop("CF_API_TOKEN", "")
            if not token:
                raise ValueError("CF_API_TOKEN is required to publish.")
            archive = args.output / archive_name
            metadata_path = args.output / "metadata.json"
            if not archive.is_file() or json.loads(metadata_path.read_text(encoding="utf-8")) != metadata:
                raise ValueError("Build the release package before publishing.")
            verify_archive(archive, files)
            upload(archive, metadata_path, token)
    except (BadZipFile, OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"CurseForge release: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
