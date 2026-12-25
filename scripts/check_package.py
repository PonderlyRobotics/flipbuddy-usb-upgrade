#!/usr/bin/env python3
"""Check the FlipBuddy manual-upgrade package.

files.sig matches upgrade.sh verify_files_manifest: data rows joined by a
newline, a trailing newline, sha256, then Ed25519. The USB signature matches
upgrade.sh verify_sig: Ed25519 over the raw 32-byte sha256. The public key is
the PUBLIC_KEY_HEX string in upgrade.sh.
"""

import ast
import hashlib
import os
import re
import sys
from pathlib import Path, PurePosixPath

try:
    from cryptography.exceptions import InvalidSignature
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
except ImportError:
    print("cryptography is not installed.", file=sys.stderr)
    raise SystemExit(1) from None

ROOT = Path(__file__).resolve().parent.parent
BLOCKED = ("bq21061", "bq27427", "bma400", "bosch")
KEY_RE = re.compile(r'^PUBLIC_KEY_HEX="([0-9a-fA-F]{64})"', re.MULTILINE)


def fail(message: str) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(1)


def blocked(rel: str) -> None:
    folded = rel.replace("\\", "/").casefold()
    for name in BLOCKED:
        if name in folded:
            fail(f"A relative path contains {name}: {rel}")


def ensure_inside(rel: str) -> Path:
    text = rel.strip().replace("\\", "/")
    drive = len(text) > 1 and text[1] == ":"
    if text == "" or text.startswith("/") or drive:
        fail(f"A path escapes the repo: {rel}")
    pure = PurePosixPath(text)
    if pure.is_absolute() or ".." in pure.parts:
        fail(f"A path escapes the repo: {rel}")
    blocked(text)
    resolved = ROOT.joinpath(*pure.parts).resolve()
    if resolved != ROOT and ROOT not in resolved.parents:
        fail(f"A path escapes the repo: {rel}")
    return resolved


def check_tree() -> None:
    for current, dirnames, filenames in os.walk(ROOT, followlinks=False):
        for name in dirnames + filenames:
            path = Path(current) / name
            rel = path.relative_to(ROOT).as_posix()
            blocked(rel)
            resolved = path.resolve()
            outside = resolved != ROOT and ROOT not in resolved.parents
            if outside:
                fail(f"A path escapes the repo: {rel}")


def sha256_file(path: Path) -> bytes:
    digest = hashlib.sha256()
    try:
        with path.open("rb") as handle:
            while True:
                chunk = handle.read(1024 * 1024)
                if not chunk:
                    break
                digest.update(chunk)
    except OSError:
        shown = path.relative_to(ROOT).as_posix()
        fail(f"A file could not be read: {shown}.")
    return digest.digest()


def load_public_key() -> Ed25519PublicKey:
    script = ROOT / "upgrade.sh"
    if not script.is_file():
        fail("upgrade.sh is missing.")
    try:
        text = script.read_text(encoding="utf-8")
    except (OSError, UnicodeError):
        fail("upgrade.sh does not pin one Ed25519 public key.")
    found = KEY_RE.findall(text)
    if len(found) != 1:
        fail("upgrade.sh does not pin one Ed25519 public key.")
    try:
        key = Ed25519PublicKey.from_public_bytes(bytes.fromhex(found[0]))
    except ValueError:
        fail("upgrade.sh does not pin one Ed25519 public key.")
    return key


def verify_ed25519(
    pub: Ed25519PublicKey, sig_path: Path, digest: bytes, label: str
) -> None:
    if not sig_path.is_file():
        fail(f"{label} does not verify.")
    try:
        sig_txt = sig_path.read_text(encoding="utf-8").strip().lower()
    except (OSError, UnicodeError):
        fail(f"{label} does not verify.")
    if len(sig_txt) != 128:
        fail(f"{label} does not verify.")
    try:
        signature = bytes.fromhex(sig_txt)
    except ValueError:
        fail(f"{label} does not verify.")
    try:
        pub.verify(signature, digest)
    except InvalidSignature:
        fail(f"{label} does not verify.")


def files_rows() -> list[list[str]]:
    path = ROOT / "files.tsv"
    if not path.is_file():
        fail("files.tsv is missing.")
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError):
        fail("files.tsv could not be read.")
    rows: list[list[str]] = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        if len(parts) != 4:
            fail("A files.tsv row does not have four columns.")
        ensure_inside(parts[3])
        rows.append(parts)
    return rows


def verify_files(pub: Ed25519PublicKey) -> None:
    rows = files_rows()
    blob = ("\n".join(" ".join(parts) for parts in rows) + "\n").encode("utf-8")
    digest = hashlib.sha256(blob).digest()
    verify_ed25519(pub, ROOT / "files.sig", digest, "files.sig")
    for parts in rows:
        file_path = ensure_inside(parts[3])
        if not file_path.is_file():
            fail(f"A files.tsv path is missing: {parts[3]}.")
        if sha256_file(file_path).hex() != parts[2].lower():
            fail(f"A files.tsv hash does not match {parts[3]}.")


def release_row() -> list[str]:
    path = ROOT / "releases.tsv"
    if not path.is_file():
        fail("releases.tsv is missing.")
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeError):
        fail("releases.tsv could not be read.")
    rows: list[list[str]] = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        if len(parts) < 5:
            fail("A releases.tsv row does not have five columns.")
        rows.append(parts)
    if len(rows) != 1:
        fail("releases.tsv does not hold one package row.")
    return rows[0]


def check_version(version: str) -> None:
    settings = ROOT / "files" / "settings.py"
    if not settings.is_file():
        fail("FIRMWARE_VERSION does not match the releases.tsv version.")
    try:
        tree = ast.parse(settings.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, SyntaxError):
        fail("FIRMWARE_VERSION does not match the releases.tsv version.")
    found: list[str] = []
    for node in tree.body:
        if not isinstance(node, ast.Assign):
            continue
        for target in node.targets:
            if not isinstance(target, ast.Name) or target.id != "FIRMWARE_VERSION":
                continue
            value = node.value
            if not isinstance(value, ast.Constant) or not isinstance(value.value, str):
                fail("FIRMWARE_VERSION does not match the releases.tsv version.")
            found.append(value.value)
    if found != [version]:
        fail("FIRMWARE_VERSION does not match the releases.tsv version.")


def check_tag(version: str) -> None:
    ref = os.environ.get("GITHUB_REF")
    if ref is None or not ref.startswith("refs/tags/"):
        return
    tag = ref[len("refs/tags/") :]
    expected = "427-" + version
    suffix = tag[len(expected) + 1 :] if tag.startswith(expected + "-") else ""
    same_image = tag == expected or (suffix.isdigit() and suffix != "0")
    if not same_image:
        fail(f"The tag is {tag}, not {expected}.")


def main() -> None:
    check_tree()
    pub = load_public_key()
    verify_files(pub)
    row = release_row()
    version = row[0]
    bin_path = ensure_inside(row[3])
    sig_path = ensure_inside(row[4])
    if not bin_path.is_file():
        fail("The USB bin is missing.")
    digest = sha256_file(bin_path)
    if digest.hex() != row[2].lower():
        fail("The USB bin sha256 does not match releases.tsv.")
    verify_ed25519(pub, sig_path, digest, "bin/flipbuddy-usb.bin.sig")
    check_version(version)
    check_tag(version)
    print("Package check passed.")


if __name__ == "__main__":
    main()
