"""Resolve the pinned release fixture using only the Python standard library."""
from __future__ import annotations

import argparse
from contextlib import contextmanager
import hashlib
import http.client
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import sys
import tarfile
import tempfile
import urllib.error
import urllib.request


DEFAULT_METADATA = Path(__file__).with_name("fixtures.json")
ALLOWED_ROOTS = (
    "magdalena_inertial/input/",
    "magdalena_inertial/expected/",
    "magdalena_muskingum/expected/",
    "rs_hydro/",
)


class FixtureFailure(ValueError):
    pass


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def safe_path(name: str) -> bool:
    path = PurePosixPath(name)
    return (
        not path.is_absolute()
        and ".." not in path.parts
        and "\\" not in name
        and path.as_posix() == name
        and any(name.startswith(root) for root in ALLOWED_ROOTS)
    )


def load_metadata(path: Path) -> dict:
    try:
        metadata = json.loads(path.read_text(encoding="utf-8"))
        if metadata["layout_version"] != 1:
            raise ValueError("unsupported layout version")
        if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", metadata["repository"]):
            raise ValueError("invalid repository")
        for field in ("release_tag", "asset_name"):
            if not re.fullmatch(r"[A-Za-z0-9_.-]+", metadata[field]):
                raise ValueError(f"invalid {field}")
        if not re.fullmatch(r"[a-f0-9]{64}", metadata["sha256"]):
            raise ValueError("invalid archive SHA-256")
        if not metadata["files"]:
            raise ValueError("empty file inventory")
        for name, info in metadata["files"].items():
            if not safe_path(name):
                raise ValueError(f"invalid fixture path: {name}")
            if not re.fullmatch(r"[a-f0-9]{64}", info["sha256"]):
                raise ValueError(f"invalid file SHA-256: {name}")
            if not isinstance(info["size"], int) or info["size"] < 0:
                raise ValueError(f"invalid file size: {name}")
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        raise FixtureFailure(f"Invalid fixture metadata {path}: {exc}") from exc
    return metadata


def verify_files(root: Path, metadata: dict) -> None:
    allowed_directories = {
        parent.as_posix()
        for name in metadata["files"]
        for parent in PurePosixPath(name).parents
    }
    if root.is_symlink():
        raise FixtureFailure("Fixture root must be an ordinary directory")
    for path in root.rglob("*"):
        name = path.relative_to(root).as_posix()
        if path.is_symlink():
            raise FixtureFailure(f"Fixture symlink is not allowed: {name}")
        if path.is_dir() and name in allowed_directories:
            continue
        if not path.is_file() or name not in metadata["files"]:
            raise FixtureFailure(f"Unexpected fixture file or directory: {name}")
    for name, info in metadata["files"].items():
        path = root / name
        # Reject links in the file or any parent inside the supplied directory.
        if any((root / parent).is_symlink() for parent in (PurePosixPath(name), *PurePosixPath(name).parents)):
            raise FixtureFailure(f"Fixture symlink is not allowed: {name}")
        if not path.is_file():
            raise FixtureFailure(f"Missing fixture file: {name}")
        if path.stat().st_size != info["size"] or sha256(path) != info["sha256"]:
            raise FixtureFailure(f"Fixture integrity check failed: {name}")


class ReleaseRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        redirected = super().redirect_request(req, fp, code, msg, headers, newurl)
        if redirected is not None:
            redirected.remove_header("Authorization")
            if not redirected.full_url.startswith("https://"):
                raise FixtureFailure("Release download redirected to a non-HTTPS URL")
        return redirected


def download_archive(metadata: dict, destination: Path) -> None:
    url = (f"https://github.com/{metadata['repository']}/releases/download/"
           f"{metadata['release_tag']}/{metadata['asset_name']}")
    headers = {"User-Agent": "mgb-regression-fixtures"}
    token = os.environ.get("MGB_GITHUB_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = urllib.request.Request(url, headers=headers)
    opener = urllib.request.build_opener(ReleaseRedirectHandler())
    try:
        with tempfile.NamedTemporaryFile(dir=destination.parent, suffix=".part", delete=False) as handle:
            temporary = Path(handle.name)
            try:
                with opener.open(request, timeout=60) as response:
                    shutil.copyfileobj(response, handle)
            finally:
                handle.close()
        if sha256(temporary) != metadata["sha256"]:
            raise FixtureFailure("Downloaded fixture archive SHA-256 mismatch")
        temporary.replace(destination)
    except urllib.error.HTTPError as exc:
        raise FixtureFailure(
            f"Fixture release download failed (HTTP {exc.code}); check the pinned release and repository access"
        ) from None
    except (OSError, urllib.error.URLError, http.client.HTTPException) as exc:
        # Error text from networking libraries may contain URLs or credentials.
        raise FixtureFailure(f"Fixture release download interrupted ({type(exc).__name__}); retry the download") from None
    finally:
        if "temporary" in locals():
            temporary.unlink(missing_ok=True)


def extract_archive(archive: Path, root: Path, metadata: dict) -> None:
    seen = set()
    try:
        with tarfile.open(archive, "r:gz") as tar:
            for member in tar:
                name = member.name
                if not member.isfile() or not safe_path(name) or name not in metadata["files"] or name in seen:
                    raise FixtureFailure(f"Unsafe or unexpected fixture archive member: {name}")
                if member.size != metadata["files"][name]["size"]:
                    raise FixtureFailure(f"Fixture archive size mismatch: {name}")
                seen.add(name)
                target = root / name
                target.parent.mkdir(parents=True, exist_ok=True)
                with tar.extractfile(member) as source, target.open("xb") as output:
                    shutil.copyfileobj(source, output)
    except (tarfile.TarError, EOFError) as exc:
        raise FixtureFailure("Invalid fixture archive") from exc
    verify_files(root, metadata)


@contextmanager
def resolve_fixtures(metadata_path: Path = DEFAULT_METADATA, fixtures_dir: Path | None = None,
                     cache_dir: Path | None = None):
    metadata = load_metadata(metadata_path)
    if fixtures_dir is not None:
        verify_files(fixtures_dir, metadata)
        yield fixtures_dir
        return
    cache = cache_dir or Path.home() / ".cache/mgb-model/regression"
    cache = cache / metadata["sha256"]
    cache.mkdir(parents=True, exist_ok=True)
    archive = cache / metadata["asset_name"]
    if archive.exists():
        if sha256(archive) != metadata["sha256"]:
            raise FixtureFailure(f"Cached fixture archive SHA-256 mismatch; remove {archive} and retry")
        print(f"Using verified fixture archive: {archive}")
    else:
        print(f"Downloading {metadata['release_tag']}/{metadata['asset_name']}")
        download_archive(metadata, archive)
    # Each run extracts into its own directory, allowing parallel CTest cases.
    with tempfile.TemporaryDirectory(prefix="mgb-fixtures-") as temporary:
        root = Path(temporary)
        extract_archive(archive, root, metadata)
        yield root


def main() -> int:
    parser = argparse.ArgumentParser(description="Download and verify the pinned regression fixture set.")
    parser.add_argument("--metadata", type=Path, default=DEFAULT_METADATA)
    parser.add_argument("--fixtures-dir", type=Path)
    parser.add_argument("--cache-dir", type=Path)
    args = parser.parse_args()
    try:
        with resolve_fixtures(args.metadata, args.fixtures_dir, args.cache_dir):
            print("Regression fixtures verified")
    except (FixtureFailure, OSError) as exc:
        print(str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
