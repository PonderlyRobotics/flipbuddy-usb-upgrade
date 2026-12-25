#!/usr/bin/env bash
# Manual FlipBuddy upgrade.
# Linux and macOS: bash upgrade.sh
# Windows: install Git for Windows, open Git Bash, then run the same command.
# Bash 3.2 is enough (the bash that ships with macOS).
set -euo pipefail

# Publisher constants. The customer does not see these names.
# See docs/MANUAL_UPGRADE.md in this firmware tree. Do not put that file in the zip.
PRODUCT_CODE="427"
PRODUCT_MARK="4.2.7"
EXPECTED_CHIP="esp32c3"
CONFIRM_WORD="UPGRADE"
PUBLIC_KEY_HEX="19694e6b6d7b8e6f741715c8f9bd638a8ae226270e4f0ababc589f4647eda8d1"

ROOT="$(cd "$(dirname "$0")" && pwd)"
CATALOG="$ROOT/releases.tsv"
FILES="$ROOT/files.tsv"

usage() {
  cat << EOF
Manual FlipBuddy upgrade.

Run: bash upgrade.sh

The script checks the update, then asks you to type ${CONFIRM_WORD}.
The cube keeps the same join name and join password.
The script saves the home Wi-Fi and the cube account, then puts them back.
You do not pair again when the script says the account was saved.
If this cube has no saved account, you pair it in the FlipBuddy app after the update.

Options, if the script asks for them:
  --port PORT     The USB name. Windows: COM5. Mac: /dev/cu.usbmodem101. Linux: /dev/ttyACM0.
  --confirm ${CONFIRM_WORD}   Skip the typed question. Use this only when you cannot type.
EOF
}

die() {
  echo "$1" >&2
  exit 1
}

py_works() {
  "$@" -c 'import sys; raise SystemExit(0 if sys.version_info[0] >= 3 else 1)' >/dev/null 2>&1
}

need_python() {
  if command -v python3 >/dev/null 2>&1 && py_works python3; then
    PY=(python3)
  elif command -v python >/dev/null 2>&1 && py_works python; then
    PY=(python)
  elif command -v py >/dev/null 2>&1 && py_works py -3; then
    PY=(py -3)
  else
    echo "Python 3 is not installed." >&2
    echo "Install Python 3 from https://www.python.org/downloads/" >&2
    echo "On Windows, enable Add python.exe to PATH." >&2
    echo "Then close this window and open a new one." >&2
    exit 1
  fi
}

# Windows Python writes \r\n. Strip CR so bash compares stay exact.
py_cap() {
  local out status
  set +e
  out="$("$@")"
  status=$?
  set -e
  printf '%s' "${out//$'\r'/}"
  return "$status"
}

need_esptool() {
  if command -v esptool >/dev/null 2>&1; then
    ESP=(esptool)
    return 0
  fi
  if "${PY[@]}" -m esptool version >/dev/null 2>&1; then
    ESP=("${PY[@]}" -m esptool)
    return 0
  fi
  echo "A required tool is missing (esptool)." >&2
  echo "Run: ${PY[*]} -m pip install --user esptool pyserial cryptography mpremote" >&2
  echo "Then close this window and open a new one." >&2
  exit 1
}

need_mpremote() {
  if command -v mpremote >/dev/null 2>&1; then
    MP=(mpremote)
    return 0
  fi
  if "${PY[@]}" -m mpremote --version >/dev/null 2>&1; then
    MP=("${PY[@]}" -m mpremote)
    return 0
  fi
  echo "A required tool is missing (mpremote)." >&2
  echo "Run: ${PY[*]} -m pip install --user esptool pyserial cryptography mpremote" >&2
  echo "Then close this window and open a new one." >&2
  exit 1
}

need_serial() {
  if "${PY[@]}" -c 'import serial' >/dev/null 2>&1; then
    return 0
  fi
  echo "A required tool is missing (pyserial)." >&2
  echo "Run: ${PY[*]} -m pip install --user esptool pyserial cryptography mpremote" >&2
  echo "Then close this window and open a new one." >&2
  exit 1
}

py_catalog() {
  py_cap "${PY[@]}" - "$CATALOG" "$1" << 'PY'
import sys
path, want = sys.argv[1], sys.argv[2]
rows = []
try:
    text = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    raise SystemExit("This folder is incomplete. Download it again. Do not continue.")
for raw in text:
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    parts = line.split()
    if len(parts) < 6:
        raise SystemExit("This folder is incomplete. Download it again. Do not continue.")
    rows.append(parts[:5] + [" ".join(parts[5:])])
if not rows:
    raise SystemExit("This folder has no update yet. Download it again.")
picked = None
if want:
    for row in rows:
        if row[0] == want:
            picked = row
            break
    if picked is None:
        raise SystemExit("That update is not in this folder. Run bash upgrade.sh with no extra words.")
else:
    picked = rows[0]
sys.stdout.write("\t".join(picked) + "\n")
PY
}

py_list() {
  py_cap "${PY[@]}" - "$CATALOG" << 'PY'
import sys
path = sys.argv[1]
try:
    text = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    raise SystemExit("This folder is incomplete. Download it again.")
n = 0
for raw in text:
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    parts = line.split()
    if len(parts) < 6:
        raise SystemExit("This folder is incomplete. Download it again.")
    date = parts[1]
    note = " ".join(parts[5:])
    print("%s    %s" % (date, note))
    n += 1
if n == 0:
    raise SystemExit(2)
PY
}

py_files() {
  py_cap "${PY[@]}" - "$FILES" "$1" << 'PY'
import sys
path, want = sys.argv[1], sys.argv[2]
try:
    text = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    raise SystemExit(0)
for raw in text:
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    parts = line.split()
    if len(parts) != 4:
        raise SystemExit("This folder is incomplete. Download it again. Do not continue.")
    if parts[0] != want:
        continue
    sys.stdout.write("\t".join(parts[1:]) + "\n")
PY
}

safe_join() {
  py_cap "${PY[@]}" -c '
import pathlib, sys
root = pathlib.Path(sys.argv[1]).resolve()
rel = sys.argv[2].replace("\\", "/").strip()
if rel.startswith("/") or (len(rel) > 1 and rel[1] == ":"):
    raise SystemExit("This folder is damaged. Download it again. Do not continue.")
parts = pathlib.PurePosixPath(rel).parts
if ".." in parts or parts == ():
    raise SystemExit("This folder is damaged. Download it again. Do not continue.")
path = root.joinpath(*parts).resolve()
if root not in path.parents and path != root:
    raise SystemExit("This folder is damaged. Download it again. Do not continue.")
text = str(path)
if len(text) >= 3 and text[1] == ":":
    text = "/" + text[0].lower() + text[2:].replace("\\", "/")
print(text)
' "$ROOT" "$1"
}

file_sha() {
  py_cap "${PY[@]}" -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"
}

verify_sig() {
  py_cap "${PY[@]}" -c '
import pathlib, sys
try:
    from cryptography.exceptions import InvalidSignature
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
except ImportError:
    raise SystemExit("A required tool is missing. Run: python -m pip install --user esptool pyserial cryptography mpremote")
pub = bytes.fromhex(sys.argv[1])
sig_txt = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8").strip().lower()
digest = bytes.fromhex(sys.argv[3])
if len(sig_txt) != 128:
    raise SystemExit("This folder is damaged or incomplete. Download it again. Do not continue.")
try:
    sig = bytes.fromhex(sig_txt)
except ValueError:
    raise SystemExit("This folder is damaged or incomplete. Download it again. Do not continue.")
try:
    Ed25519PublicKey.from_public_bytes(pub).verify(sig, digest)
except InvalidSignature:
    raise SystemExit("This folder is damaged or incomplete. Download it again. Do not continue.")
' "$PUBLIC_KEY_HEX" "$1" "$2"
}

verify_files_manifest() {
  py_cap "${PY[@]}" -c '
import hashlib, pathlib, sys
try:
    from cryptography.exceptions import InvalidSignature
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
except ImportError:
    raise SystemExit("A required tool is missing. Run: python -m pip install --user esptool pyserial cryptography mpremote")
root = pathlib.Path(sys.argv[1])
pub = bytes.fromhex(sys.argv[2])
text = (root / "files.tsv").read_text(encoding="utf-8")
rows = []
for raw in text.splitlines():
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    parts = line.split()
    if len(parts) != 4:
        raise SystemExit(1)
    rows.append(" ".join(parts))
blob = ("\n".join(rows) + "\n").encode("utf-8")
digest = hashlib.sha256(blob).digest()
sig_path = root / "files.sig"
if not sig_path.is_file():
    raise SystemExit(1)
sig_txt = sig_path.read_text(encoding="utf-8").strip().lower()
if len(sig_txt) != 128:
    raise SystemExit(1)
try:
    Ed25519PublicKey.from_public_bytes(pub).verify(bytes.fromhex(sig_txt), digest)
except InvalidSignature:
    raise SystemExit(1)
' "$ROOT" "$PUBLIC_KEY_HEX"
}

list_ports() {
  "${PY[@]}" -c '
from serial.tools import list_ports
rows = []
for port in list_ports.comports():
    if port.vid is None:
        continue
    if port.device:
        rows.append(port.device)
print("\n".join(rows))
'
}

load_one() {
  local want="$1"
  local line
  line="$(py_catalog "$want")" || exit 1
  IFS="$(printf '\t')" read -r REL_VER REL_DATE REL_SHA REL_BIN REL_SIG REL_NOTE << EOF
$line
EOF
  REL_BIN_PATH="$(safe_join "$REL_BIN")"
  REL_SIG_PATH="$(safe_join "$REL_SIG")"
}

check_release() {
  local dest sha rel path got
  [[ -f "$REL_BIN_PATH" ]] || die "This folder is incomplete. Download it again. Do not continue."
  case "$REL_BIN" in
    *ota-app*) die "This folder is damaged. Download it again. Do not continue." ;;
  esac
  got="$(file_sha "$REL_BIN_PATH")"
  if [[ "${got}" != "${REL_SHA}" ]]; then
    die "This folder is damaged or incomplete. Download it again. Do not continue."
  fi
  [[ -f "$REL_SIG_PATH" ]] || die "This folder is incomplete. Download it again. Do not continue."
  if ! verify_sig "$REL_SIG_PATH" "$REL_SHA"; then
    die "This folder is damaged or incomplete. Download it again. Do not continue."
  fi
  local n=0
  while IFS="$(printf '\t')" read -r dest sha rel; do
    [[ -n "${dest:-}" ]] || continue
    path="$(safe_join "$rel")"
    [[ -f "$path" ]] || die "This folder is incomplete. Download it again. Do not continue."
    got="$(file_sha "$path")"
    if [[ "$got" != "$sha" ]]; then
      die "This folder is damaged or incomplete. Download it again. Do not continue."
    fi
    n=$((n + 1))
  done << EOF
$(py_files "$REL_VER")
EOF
  if [[ "$n" -lt 1 ]]; then
    die "This folder is incomplete. Download it again. Do not continue."
  fi
  verify_files_manifest || die "This folder is damaged or incomplete. Download it again. Do not continue."
  if [[ -n "${REL_NOTE:-}" ]]; then
    if ! printf '%s' "$REL_NOTE" | py_cap "${PY[@]}" -c '
import sys
text = sys.stdin.read()
if any(ord(ch) < 32 or ord(ch) == 127 for ch in text):
    raise SystemExit(1)
'; then
      die "This folder is damaged. Download it again. Do not continue."
    fi
  fi
  echo "The update file is complete."
  if [[ -n "${REL_NOTE:-}" ]]; then
    echo "${REL_DATE}"
    echo "${REL_NOTE}"
  fi
}

pick_port() {
  local listed one count
  if [[ -n "${PORT:-}" ]]; then
    return 0
  fi
  listed="$(list_ports || true)"
  count=0
  one=""
  while IFS= read -r row; do
    [[ -n "$row" ]] || continue
    count=$((count + 1))
    one="$row"
  done << EOF
$listed
EOF
  if [[ "$count" -eq 1 ]]; then
    PORT="$one"
    echo "The cube is on ${PORT}."
    return 0
  fi
  if [[ "$count" -eq 0 ]]; then
    echo "The script does not see the cube." >&2
    echo "Use a USB cable that carries data. A charge-only cable will not work." >&2
    echo "Close any other program that talks to the cube." >&2
    echo "Then run: bash upgrade.sh" >&2
    exit 1
  fi
  echo "More than one USB device is connected." >&2
  echo "Unplug the other devices, or pass the cube name." >&2
  echo "Windows example: bash upgrade.sh --port COM5" >&2
  echo "Mac example: bash upgrade.sh --port /dev/cu.usbmodem101" >&2
  echo "Linux example: bash upgrade.sh --port /dev/ttyACM0" >&2
  echo "Devices the script can see:" >&2
  echo "$listed" >&2
  exit 1
}

confirm_upgrade() {
  local ans ans_up
  echo ""
  if [[ "${ACCOUNT_SAVED:-}" == "1" ]]; then
    echo "The cube on ${PORT} keeps its join password, home Wi-Fi, and account."
    echo "You do not pair again."
  elif [[ "${WIFI_SAVED:-}" == "1" ]]; then
    echo "The cube on ${PORT} keeps its join password and its home Wi-Fi."
    echo "This cube has no saved account. You will pair it in the FlipBuddy app after the update."
  else
    echo "The cube on ${PORT} keeps its join password."
    echo "This cube has no saved account. You will pair it in the FlipBuddy app after the update."
  fi
  echo "Do not unplug the cube until the script says the update is complete."
  if [[ -n "${CONFIRM:-}" ]]; then
    ans_up="$(printf '%s' "$CONFIRM" | tr '[:lower:]' '[:upper:]')"
    [[ "$ans_up" == "$CONFIRM_WORD" ]] || die "Type ${CONFIRM_WORD} to continue. The cube was not changed."
    return 0
  fi
  if [[ ! -t 0 ]]; then
    die "This window cannot accept typing. Run: bash upgrade.sh --confirm ${CONFIRM_WORD} --port PORT"
  fi
  echo ""
  echo "Type ${CONFIRM_WORD} and press Enter. Anything else stops. The cube is not changed yet."
  read -r ans
  ans_up="$(printf '%s' "$ans" | tr '[:lower:]' '[:upper:]')"
  [[ "$ans_up" == "$CONFIRM_WORD" ]] || die "Stopped. The cube was not changed."
}

temp_base() {
  printf '%s\n' "${TMPDIR:-${TEMP:-${TMP:-/tmp}}}"
}

join_backup_path() {
  printf '%s\n' "$(temp_base)/flipbuddy-upgrade-join-${CHIP_MAC}"
}

account_backup_path() {
  printf '%s\n' "$(temp_base)/flipbuddy-upgrade-account-${CHIP_MAC}"
}

write_private() {
  local path="$1"
  if [[ -L "$path" ]]; then
    echo "A saved file on this computer is not a normal file." >&2
    echo "The cube was not changed." >&2
    return 1
  fi
  py_cap "${PY[@]}" -c '
import os, sys
path = sys.argv[1]
data = sys.stdin.buffer.read()
flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
fd = os.open(path, flags, 0o600)
os.write(fd, data)
os.close(fd)
os.chmod(path, 0o600)
' "$path"
}

# Print a saved join password, or nothing. Never echo it.
parse_join_password() {
  "${PY[@]}" -c '
import sys
alpha = set("23456789ABCDEFGHJKMNPQRSTVWXYZ")
found = ""
for line in sys.stdin.read().splitlines():
    text = line.strip()
    if 8 <= len(text) <= 63 and set(text) <= alpha:
        found = text
if not found:
    raise SystemExit(1)
sys.stdout.write(found)
'
}

cube_session() {
  local out status
  set +e
  out="$("${PY[@]}" - "$@" << 'PY'
import base64
import errno
import os
import pathlib
import sys
import time

WAIT_S = float(os.environ.get("FLIPBUDDY_REPL_WAIT", "60"))
CHUNK = 8192
ALPHA = set("23456789ABCDEFGHJKMNPQRSTVWXYZ")

READ_NVS = """
import esp32
try:
    import ubinascii as binascii
except ImportError:
    import binascii
nvs = esp32.NVS("cred")
buf = bytearray(64)
size = 0
try:
    size = nvs.get_blob("appsk", buf)
except Exception:
    size = 0
if not size:
    print("NOJOIN")
else:
    try:
        print("JOIN:" + buf[:size].decode())
    except Exception:
        print("NOJOIN")
buf = bytearray(1024)
size = 0
try:
    size = nvs.get_blob("json", buf)
except OSError as exc:
    name = str(exc)
    if "NOT_FOUND" in name:
        print("NOCRED")
    else:
        print("TOOBIG")
    size = -1
if size == 0:
    print("NOCRED")
elif size > 0:
    if size >= len(buf):
        print("TOOBIG")
    else:
        print("CRED:" + binascii.hexlify(buf[:size]).decode())
"""

RESTORE_NVS = """
import esp32
try:
    import ubinascii as binascii
except ImportError:
    import binascii
nvs = esp32.NVS("cred")
try:
    raw = open("cred.hex").read().strip()
except OSError:
    raw = ""
if raw:
    nvs.set_blob("json", binascii.unhexlify(raw))
try:
    psk = open("appsk.txt").read().strip()
except OSError:
    psk = ""
if psk:
    nvs.set_blob("appsk", psk.encode())
nvs.commit()
import os
for name in ("cred.hex", "appsk.txt"):
    try:
        os.remove(name)
    except OSError:
        pass
print("RESTORE_OK")
"""

RESET_NVS = "import machine\nmachine.reset()\n"


def main(argv):
    mode = argv[1] if len(argv) > 1 else ""
    try:
        if mode == "capture":
            capture(argv[2], argv[3], argv[4])
        elif mode == "install":
            install(argv[2], argv[3], argv[4], argv[5])
        else:
            print("CAPTURE BAD")
    except Exception:
        print("INSTALL FAIL" if mode == "install" else "CAPTURE BAD")


def open_once(port):
    import serial

    ser = serial.Serial()
    ser.port = port
    ser.baudrate = 115200
    ser.timeout = 0.2
    ser.write_timeout = 0.4
    ser.dsrdtr = False
    ser.rtscts = False
    # Leave DTR and RTS asserted. Clearing them on this USB port
    # reboots the cube into the ROM, so the prompt never arrives.
    ser.open()
    return ser


def send(ser, data):
    raw = bytes(data)
    fd = None
    fileno = getattr(ser, "fileno", None)
    if callable(fileno):
        try:
            fd = fileno()
        except Exception:
            fd = None
    if fd is not None and _write_fd(fd, raw):
        return True
    try:
        ser.write(raw)
    except Exception:
        return False
    return True


def _write_fd(fd, raw):
    view = raw
    deadline = time.monotonic() + max(2.0, len(raw) / 200.0)
    while view and time.monotonic() < deadline:
        try:
            n = os.write(fd, view)
        except OSError as exc:
            if exc.errno in (errno.EAGAIN, errno.EWOULDBLOCK, errno.EINTR):
                time.sleep(0.02)
                continue
            return False
        if n <= 0:
            time.sleep(0.02)
            continue
        view = view[n:]
    return not view


def open_port(port):
    # esptool has just reset the cube. Opening during that reset
    # never reaches MicroPython. A short wait avoids it.
    if WAIT_S >= 5:
        time.sleep(2)
    deadline = time.monotonic() + min(WAIT_S, 15)
    last = None
    while True:
        try:
            return open_once(port)
        except Exception as exc:
            last = exc
            if time.monotonic() >= deadline:
                raise last
            time.sleep(0.2)


def saw_line(blob, text):
    for raw in blob.decode("utf-8", "replace").splitlines():
        if raw.strip() == text:
            return True
    return False


def wait_prompt(ser):
    deadline = time.monotonic() + WAIT_S
    buf = b""
    while time.monotonic() < deadline:
        send(ser, b"\r\x03")
        try:
            chunk = ser.read(256) or b""
        except Exception:
            chunk = b""
        if chunk:
            buf = (buf + chunk)[-4096:]
            if b"raw REPL" in buf and b">>>" not in buf:
                send(ser, b"\x02")
            if b">>>" in buf:
                return True
        time.sleep(0.05)
    return False


def drain(ser):
    end = time.monotonic() + 0.3
    while time.monotonic() < end:
        if not ser.read(256):
            return


def _read_exact(ser, count, timeout):
    buf = b""
    deadline = time.monotonic() + timeout
    while len(buf) < count and time.monotonic() < deadline:
        try:
            chunk = ser.read(count - len(buf)) or b""
        except Exception:
            chunk = b""
        if chunk:
            buf += chunk
        else:
            time.sleep(0.005)
    return buf


def _read_until(ser, token, timeout):
    buf = b""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline and token not in buf:
        try:
            chunk = ser.read(64) or b""
        except Exception:
            chunk = b""
        if chunk:
            buf += chunk
        else:
            time.sleep(0.01)
    return buf


def _waiting(ser):
    try:
        return int(ser.in_waiting)
    except Exception:
        return 0


def paste(ser, code, timeout=20):
    # Raw paste: the cube sends its stdin window and an ack when that
    # window is free. The host never chooses the chunk size.
    body = code.strip().encode("utf-8") + b"\n"
    for _attempt in range(4):
        send(ser, b"\r\x03\x03")
        time.sleep(0.02)
        drain(ser)
        send(ser, b"\x01")
        banner = _read_until(ser, b"raw REPL; CTRL-B to exit\r\n>", 2)
        if b"raw REPL; CTRL-B to exit" not in banner:
            continue
        if not send(ser, b"\x05A\x01"):
            continue
        kind = _read_exact(ser, 2, 2)
        if kind != b"R\x01":
            continue
        winb = _read_exact(ser, 2, 2)
        if len(winb) != 2:
            continue
        window = winb[0] | (winb[1] << 8)
        if window < 8 or window > 1024:
            continue
        remain = window
        offset = 0
        ok = True
        while offset < len(body):
            while remain == 0 or _waiting(ser):
                ack = _read_exact(ser, 1, 2)
                if ack == b"\x01":
                    remain += window
                elif ack == b"\x04":
                    send(ser, b"\x04")
                    ok = False
                    break
                elif not ack:
                    if remain == 0:
                        ok = False
                    break
                else:
                    ok = False
                    break
            if not ok:
                break
            # The device window is the software buffer. The USB FIFO is 64
            # bytes, so one write of the whole window drops its tail.
            part = body[offset : offset + min(remain, 64)]
            if not part or not send(ser, part):
                ok = False
                break
            remain -= len(part)
            offset += len(part)
        if not ok or offset < len(body):
            continue
        while _waiting(ser):
            ack = _read_exact(ser, 1, 0.2)
            if ack != b"\x01":
                break
        try:
            ser.write(b"\x04")
        except Exception:
            continue
        out = _read_until(ser, b"\x04", timeout)
        _read_until(ser, b"\x04", 2)
        if b"\x04" in out:
            return out.split(b"\x04", 1)[0]
    return b""


def parse_capture(blob):
    join = None
    account = None
    for raw in blob.decode("utf-8", "replace").splitlines():
        line = raw.strip()
        if line == "NOJOIN":
            join = ""
        elif line.startswith("JOIN:") and len(line) > 5:
            join = line[5:]
        elif line == "NOCRED":
            account = "NOCRED"
        elif line == "TOOBIG":
            account = "TOOBIG"
        elif line.startswith("CRED:") and len(line) > 5:
            account = line[5:]
    return join, account


def psk_ok(text):
    return 8 <= len(text) <= 63 and set(text) <= ALPHA


def write_private(path, data):
    if os.path.islink(path):
        raise OSError("link")
    flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    fd = os.open(path, flags, 0o600)
    try:
        os.write(fd, data)
    finally:
        os.close(fd)
    os.chmod(path, 0o600)


def capture(port, join_path, account_path):
    try:
        ser = open_port(port)
    except Exception:
        print("CAPTURE NOPROMPT")
        return
    try:
        if not wait_prompt(ser):
            print("CAPTURE NOPROMPT")
            return
        reply = paste(ser, READ_NVS)
    finally:
        ser.close()
    join, account = parse_capture(reply)
    if join is None or account is None:
        print("CAPTURE BAD")
        return
    if join == "":
        jmark = "NOJOIN"
    elif psk_ok(join):
        write_private(join_path, join.encode("ascii"))
        jmark = "JOIN_OK"
    else:
        print("CAPTURE BAD")
        return
    if account == "NOCRED":
        amark = "NOCRED"
    elif account == "TOOBIG":
        amark = "TOOBIG"
    else:
        try:
            raw = bytes.fromhex(account)
        except ValueError:
            print("CAPTURE BAD")
            return
        write_private(account_path, raw)
        amark = "OK"
    print("CAPTURE %s %s" % (jmark, amark))


def chunk_code(dest, mode, raw):
    coded = base64.b64encode(raw).decode("ascii")
    return (
        "import ubinascii\n"
        "f = open(%r, %r)\n"
        "f.write(ubinascii.a2b_base64(%r))\n"
        "f.close()\n"
        "print('WROTE')\n" % (dest, mode, coded)
    )


def write_device(ser, dest, data):
    mode = "wb"
    start = 0
    while True:
        part = data[start : start + CHUNK]
        reply = paste(ser, chunk_code(dest, mode, part))
        if not saw_line(reply, "WROTE"):
            return False
        start += len(part)
        if start >= len(data):
            return True
        mode = "ab"


def read_manifest(path):
    rows = []
    for raw in pathlib.Path(path).read_text(encoding="utf-8").splitlines():
        if not raw.strip():
            continue
        dest, host = raw.split("\t", 1)
        rows.append((dest, host))
    return rows


def reset_to_run(ser):
    # USB reset into the program. DTR stays asserted so the cube
    # does not stay in download mode. RTS is the reset pulse.
    # This replaces holding the reset button.
    try:
        ser.dtr = True
        ser.rts = True
        time.sleep(0.2)
        ser.rts = False
    except Exception:
        return
    time.sleep(0.2)


def install(port, join_path, account_path, manifest):
    try:
        ser = open_port(port)
    except Exception:
        print("INSTALL FAIL")
        return
    reset_to_run(ser)
    try:
        ser.close()
    except Exception:
        pass
    time.sleep(1.0)
    try:
        ser = open_port(port)
    except Exception:
        print("INSTALL FAIL")
        return
    try:
        if not wait_prompt(ser):
            print("INSTALL FAIL")
            return
        rows = read_manifest(manifest)
        total = len(rows)
        for index, (dest, host) in enumerate(rows, start=1):
            print("Copying %s (%s of %s)." % (dest, index, total), file=sys.stderr)
            if not write_device(ser, dest, pathlib.Path(host).read_bytes()):
                print("INSTALL FAIL")
                return
        account = pathlib.Path(account_path)
        if account.is_file() and not account.is_symlink():
            if not write_device(ser, "cred.hex", account.read_bytes().hex().encode("ascii")):
                print("INSTALL FAIL")
                return
        join = pathlib.Path(join_path)
        if join.is_file() and not join.is_symlink():
            if not write_device(ser, "appsk.txt", join.read_bytes()):
                print("INSTALL FAIL")
                return
        reply = paste(ser, RESTORE_NVS)
        if not saw_line(reply, "RESTORE_OK"):
            print("INSTALL FAIL")
            return
        paste(ser, RESET_NVS, timeout=3)
    finally:
        ser.close()
    print("INSTALL OK")


main(sys.argv)
PY
)"
  status=$?
  set -e
  printf '%s' "${out//$'\r'/}"
  return "$status"
}

account_flags() {
  py_cap "${PY[@]}" -c '
import json, sys
try:
    data = json.load(open(sys.argv[1], encoding="utf-8"))
except (OSError, ValueError):
    print("0 0")
    raise SystemExit(0)
if not isinstance(data, dict):
    print("0 0")
    raise SystemExit(0)
paired = bool(str(data.get("device_id") or "").strip() and str(data.get("device_token") or "").strip())
wifi = data.get("wifi")
has_wifi = isinstance(wifi, dict) and any(
    isinstance(item, dict) and str(item.get("ssid") or "").strip() for item in wifi.values()
)
print(("1" if paired else "0") + " " + ("1" if has_wifi else "0"))
' "$1"
}

apply_account_flags() {
  local flags paired wifi
  flags="$(account_flags "$1")"
  paired="${flags%% *}"
  wifi="${flags##* }"
  ACCOUNT_SAVED="$paired"
  WIFI_SAVED="$wifi"
  [[ "$paired" == "1" || "$wifi" == "1" ]]
}

# AP mode does not read the USB prompt, so mpremote waits there forever.
# The join password and the account blob are in the NVS partition.
# Read that with the ROM before anything is erased.
nvs_capture() {
  local bin
  bin="$(mktemp)"
  if ! "${ESP[@]}" --chip "$EXPECTED_CHIP" --port "$PORT" --baud 115200 read-flash 0x9000 0x4000 "$bin" >/dev/null 2>&1; then
    rm -f "$bin"
    echo "CAPTURE BAD"
    return 0
  fi
  "${PY[@]}" - "$bin" "$(join_backup_path)" "$(account_backup_path)" << 'PY'
import os
import sys

PAGE = 4096
ALPHA = set("23456789ABCDEFGHJKMNPQRSTVWXYZ")
blob = open(sys.argv[1], "rb").read()
join_path, account_path = sys.argv[2], sys.argv[3]
pages = []
for off in range(0, len(blob), PAGE):
    page = blob[off : off + PAGE]
    if len(page) < PAGE:
        break
    state = int.from_bytes(page[0:4], "little")
    if state == 0xFFFFFFFF:
        continue
    seq = int.from_bytes(page[4:8], "little")
    pages.append((seq, page))
pages.sort()
namespaces = {}
items = {}
for _seq, page in pages:
    index = 32
    while index + 32 <= PAGE:
        ent = page[index : index + 32]
        ns, typ, span = ent[0], ent[1], ent[2]
        if ns == 0xFF:
            break
        if span < 1 or index + span * 32 > PAGE:
            index += 32
            continue
        key = ent[8:24].split(b"\x00", 1)[0].decode("ascii", "replace")
        if ns == 0 and typ == 0x01 and key:
            namespaces[ent[24]] = key
        if typ == 0x42 and key:
            size = int.from_bytes(ent[24:26], "little")
            items[(ns, key)] = page[index + 32 : index + span * 32][:size]
        index += span * 32
cred = next((idx for idx, name in namespaces.items() if name == "cred"), None)
appsk = items.get((cred, "appsk"), b"")
account = items.get((cred, "json"))

def write_private(path, data):
    if os.path.islink(path):
        raise OSError("link")
    flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    fd = os.open(path, flags, 0o600)
    try:
        os.write(fd, data)
    finally:
        os.close(fd)
    os.chmod(path, 0o600)

if not appsk:
    jmark = "NOJOIN"
elif 8 <= len(appsk) <= 63 and set(appsk.decode("ascii", "replace")) <= ALPHA:
    write_private(join_path, appsk)
    jmark = "JOIN_OK"
else:
    print("CAPTURE BAD")
    raise SystemExit(0)
if account is None:
    amark = "NOCRED"
elif len(account) >= 1024:
    amark = "TOOBIG"
else:
    write_private(account_path, account)
    amark = "OK"
print("CAPTURE %s %s" % (jmark, amark))
PY
  rm -f "$bin"
}

save_secrets() {
  local join account line kind jmark amark
  join="$(join_backup_path)"
  account="$(account_backup_path)"
  line="$(spin_stdout "Reading the cube. Nothing is erased yet." nvs_capture || true)"
  kind=""
  jmark=""
  amark=""
  read -r kind jmark amark << EOF || true
$line
EOF
  if [[ "$jmark" == "JOIN_OK" ]]; then
    JOIN_BACKUP="$join"
    echo "The join password is saved on this computer."
  elif [[ -f "$join" && ! -L "$join" ]] && parse_join_password < "$join" >/dev/null; then
    JOIN_BACKUP="$join"
    echo "The script will use the join password saved for this cube from the last attempt."
  else
    echo "The script could not save the cube join password." >&2
    echo "Leave the cube plugged in and run bash upgrade.sh again." >&2
    return 1
  fi
  if [[ "$amark" == "TOOBIG" || "$amark" == "BAD" || "$jmark" == "BAD" ]]; then
    echo "The script could not save the home Wi-Fi and the cube account." >&2
    echo "Leave the cube plugged in and run bash upgrade.sh again." >&2
    return 1
  fi
  if [[ "$amark" == "OK" ]] && apply_account_flags "$account"; then
    chmod 600 "$account" 2>/dev/null || true
    if [[ "$ACCOUNT_SAVED" == "1" ]]; then
      echo "The home Wi-Fi and the cube account are saved on this computer."
    else
      echo "The home Wi-Fi is saved on this computer."
    fi
    return 0
  fi
  if [[ -f "$account" && ! -L "$account" ]] && apply_account_flags "$account"; then
    if [[ "$ACCOUNT_SAVED" == "1" ]]; then
      echo "The script will use the home Wi-Fi and account saved for this cube from the last attempt."
    else
      echo "The script will use the home Wi-Fi saved for this cube from the last attempt."
    fi
    return 0
  fi
  ACCOUNT_SAVED="0"
  WIFI_SAVED="0"
  return 0
}

mp_try() {
  local tries=0
  while [[ "$tries" -lt 8 ]]; do
    if "$@"; then
      return 0
    fi
    tries=$((tries + 1))
    sleep 1
  done
  return 1
}

mp_capture() {
  local script raw
  script="$(mktemp)"
  raw="$(mktemp)"
  cat > "$script" << 'PY'
import esp32
try:
    import ubinascii as binascii
except ImportError:
    import binascii
nvs = esp32.NVS("cred")
buf = bytearray(64)
size = 0
try:
    size = nvs.get_blob("appsk", buf)
except Exception:
    size = 0
if not size:
    print("NOJOIN")
else:
    print("JOIN:" + buf[:size].decode())
buf = bytearray(4096)
size = 0
try:
    size = nvs.get_blob("json", buf)
except Exception as exc:
    print("NOCRED" if "NOT_FOUND" in str(exc) else "TOOBIG")
    size = -1
if size == 0:
    print("NOCRED")
elif size > 0:
    print("CRED:" + binascii.hexlify(buf[:size]).decode())
PY
  if ! mp_try "${MP[@]}" connect "$PORT" run "$script" >"$raw" 2>/dev/null; then
    rm -f "$script" "$raw"
    echo "CAPTURE BAD"
    return 0
  fi
  "${PY[@]}" -c '
import os, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
join = None
account = None
for line in text.splitlines():
    line = line.strip()
    if line == "NOJOIN":
        join = ""
    elif line.startswith("JOIN:") and len(line) > 5:
        join = line[5:]
    elif line == "NOCRED":
        account = "NOCRED"
    elif line == "TOOBIG":
        account = "TOOBIG"
    elif line.startswith("CRED:") and len(line) > 5:
        account = line[5:]
alpha = set("23456789ABCDEFGHJKMNPQRSTVWXYZ")
def psk_ok(text):
    return 8 <= len(text) <= 63 and set(text) <= alpha
if join is None or account is None:
    print("CAPTURE BAD")
    raise SystemExit(0)
if join == "":
    jmark = "NOJOIN"
elif psk_ok(join):
    fd = os.open(sys.argv[2], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    os.write(fd, join.encode("ascii"))
    os.close(fd)
    jmark = "JOIN_OK"
else:
    print("CAPTURE BAD")
    raise SystemExit(0)
if account in ("NOCRED", "TOOBIG"):
    print("CAPTURE %s %s" % (jmark, account))
    raise SystemExit(0)
try:
    data = bytes.fromhex(account)
except ValueError:
    print("CAPTURE BAD")
    raise SystemExit(0)
fd = os.open(sys.argv[3], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
os.write(fd, data)
os.close(fd)
print("CAPTURE %s OK" % jmark)
' "$raw" "$(join_backup_path)" "$(account_backup_path)"
  rm -f "$script" "$raw"
}

copy_one() {
  mp_try "${MP[@]}" connect "$PORT" cp "$1" ":$2" >/dev/null
}

copy_app_files() {
  local manifest dest sha rel path n total restore tmpdir join account
  manifest="$(mktemp)"
  while IFS="$(printf '\t')" read -r dest sha rel; do
    [[ -n "${dest:-}" ]] || continue
    path="$(safe_join "$rel")"
    printf '%s\t%s\n' "$dest" "$path" >> "$manifest"
  done << EOF
$(py_files "$REL_VER")
EOF
  total="$(grep -c . "$manifest" || true)"
  n=0
  while IFS="$(printf '\t')" read -r dest path; do
    n=$((n + 1))
    echo "Copying ${dest} (${n} of ${total})."
    if ! copy_one "$path" "$dest"; then
      rm -f "$manifest"
      return 1
    fi
  done < "$manifest"
  rm -f "$manifest"
  restore="$(mktemp)"
  tmpdir="$(mktemp -d)"
  cat > "$restore" << 'PY'
import esp32
try:
    import ubinascii as binascii
except ImportError:
    import binascii
nvs = esp32.NVS("cred")
try:
    raw = open("cred.hex").read().strip()
except OSError:
    raw = ""
if raw:
    nvs.set_blob("json", binascii.unhexlify(raw))
try:
    psk = open("appsk.txt").read().strip()
except OSError:
    psk = ""
if psk:
    nvs.set_blob("appsk", psk.encode())
nvs.commit()
import os
for name in ("cred.hex", "appsk.txt"):
    try:
        os.remove(name)
    except OSError:
        pass
print("RESTORE_OK")
PY
  join="$(join_backup_path)"
  account="$(account_backup_path)"
  if [[ -f "$join" ]]; then
    cp "$join" "$tmpdir/appsk.txt"
    chmod 600 "$tmpdir/appsk.txt"
    if ! copy_one "$tmpdir/appsk.txt" "appsk.txt"; then
      rm -rf "$tmpdir" "$restore"
      return 1
    fi
  fi
  if [[ -f "$account" ]]; then
    "${PY[@]}" -c 'import pathlib,sys; pathlib.Path(sys.argv[2]).write_text(pathlib.Path(sys.argv[1]).read_bytes().hex())' "$account" "$tmpdir/cred.hex"
    chmod 600 "$tmpdir/cred.hex"
    if ! copy_one "$tmpdir/cred.hex" "cred.hex"; then
      rm -rf "$tmpdir" "$restore"
      return 1
    fi
  fi
  if ! "${MP[@]}" connect "$PORT" run "$restore" | grep -q "RESTORE_OK"; then
    rm -rf "$tmpdir" "$restore"
    return 1
  fi
  "${MP[@]}" connect "$PORT" reset >/dev/null 2>&1 || true
  rm -rf "$tmpdir" "$restore"
}


# Show one line while a command runs. On a terminal the mark turns.
# The command text stays hidden unless the command fails.
_spin_wait() {
  local pid="$1"
  local msg="$2"
  local i=0
  local glyph status=0
  local marks='|/-\'
  if [[ -t 2 ]]; then
    while kill -0 "$pid" 2>/dev/null; do
      glyph="${marks:$((i % 4)):1}"
      printf '\r%s %s' "$msg" "$glyph" >&2
      i=$((i + 1))
      sleep 0.2
    done
    wait "$pid" || status=$?
    printf '\r%s  \n' "$msg" >&2
    return "$status"
  fi
  printf '%s\n' "$msg" >&2
  wait "$pid" || status=$?
  return "$status"
}

step_text() {
  local msg="$1"
  shift
  local log pid status=0
  log="$(mktemp)"
  "$@" >"$log" 2>&1 &
  pid=$!
  _spin_wait "$pid" "$msg" || status=$?
  if [[ "$status" -ne 0 ]]; then
    cat "$log" >&2
  fi
  cat "$log"
  rm -f "$log"
  return "$status"
}

spin_stdout() {
  local msg="$1"
  shift
  local log pid status=0
  log="$(mktemp)"
  "$@" >"$log" &
  pid=$!
  _spin_wait "$pid" "$msg" || status=$?
  cat "$log"
  rm -f "$log"
  return "$status"
}

read_chip_mac() {
  local out
  if ! out="$(step_text "Checking the cube." "${ESP[@]}" --chip "$EXPECTED_CHIP" --port "$PORT" --baud 115200 chip-id)"; then
    echo "The script does not see a FlipBuddy cube on ${PORT}." >&2
    echo "Use a USB cable that carries data. Close any other program that uses the cube." >&2
    return 1
  fi
  CHIP_MAC="$(printf '%s\n' "$out" | sed -n 's/.*MAC:[[:space:]]*\([0-9A-Fa-f:]\{17\}\).*/\1/p' | head -n 1 | tr -d ':\r' | tr 'A-F' 'a-f')"
  if [[ -z "$CHIP_MAC" ]]; then
    echo "The script could not read the cube identity." >&2
    echo "The cube was not changed." >&2
    return 1
  fi
}

drop_backups() {
  rm -f "$(join_backup_path)" "$(account_backup_path)"
}

do_flash() {
  read_chip_mac || exit 1
  save_secrets || exit 1
  confirm_upgrade
  check_release >/dev/null
  if ! step_text "Erasing the cube." "${ESP[@]}" --chip "$EXPECTED_CHIP" --port "$PORT" --baud 460800 erase-flash >/dev/null; then
    echo "The erase did not finish." >&2
    echo "The saved join password and account are still on this computer." >&2
    echo "Leave the cube plugged in. Run bash upgrade.sh again." >&2
    exit 1
  fi
  if ! step_text "Writing the new program." "${ESP[@]}" --chip "$EXPECTED_CHIP" --port "$PORT" --baud 460800 write-flash 0 "$REL_BIN_PATH" >/dev/null; then
    echo "The cube was erased. The new program was not written." >&2
    echo "The saved join password and account are still on this computer." >&2
    echo "Leave the cube plugged in. Run bash upgrade.sh again." >&2
    exit 1
  fi
  echo "Copying the program onto the cube. Do not press the reset button."
  if ! copy_app_files; then
    echo "The cube was erased. The program was not finished." >&2
    echo "The saved join password and account are still on this computer." >&2
    echo "Leave the cube plugged in. Run bash upgrade.sh again." >&2
    exit 1
  fi
  drop_backups
  echo "The update is complete."
  echo "Unplug the cube. Plug it in again."
  if [[ "${ACCOUNT_SAVED:-}" != "1" ]]; then
    echo "Open the FlipBuddy app and pair the cube."
  fi
}

ACTION="flash"
WANT=""
PORT="${AMPY_PORT:-}"
CONFIRM=""
JOIN_BACKUP=""
ACCOUNT_SAVED="0"
WIFI_SAVED="0"
CHIP_MAC=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --list) ACTION="list" ;;
    --check) ACTION="check" ;;
    --port)
      shift
      [[ $# -gt 0 ]] || die "--port needs the USB name. Example: COM5"
      PORT="$1"
      ;;
    --confirm)
      shift
      [[ $# -gt 0 ]] || die "Type ${CONFIRM_WORD} after --confirm."
      CONFIRM="$1"
      ;;
    --) shift; break ;;
    -*) die "Unknown option: $1. Run: bash upgrade.sh --help" ;;
    *)
      [[ -z "$WANT" ]] || die "Run bash upgrade.sh with no extra words."
      WANT="$1"
      ;;
  esac
  shift
done

need_python

if [[ "$ACTION" == "list" ]]; then
  echo "Updates in this folder:"
  set +e
  py_list
  list_status=$?
  set -e
  if [[ "$list_status" -eq 0 ]]; then
    exit 0
  fi
  if [[ "$list_status" -eq 2 ]]; then
    echo "This folder has no update yet. Download it again."
    exit 0
  fi
  exit "$list_status"
fi

load_one "$WANT"
check_release

if [[ "$ACTION" == "check" ]]; then
  exit 0
fi

need_esptool
need_mpremote
need_serial
pick_port
do_flash
