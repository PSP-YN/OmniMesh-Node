#!/usr/bin/env bash
set -Eeuo pipefail

REPO="PSP-YN/OmniMesh-Node"
OS="$(uname -s)"
ARCH="$(uname -m)"
case "$OS:$ARCH" in
  Linux:x86_64) ASSET="omnimesh-linux-x86_64.tar.gz" ;;
  Darwin:x86_64) ASSET="omnimesh-macos-x86_64.tar.gz" ;;
  Darwin:arm64|Darwin:aarch64) ASSET="omnimesh-macos-aarch64.tar.gz" ;;
  *) echo "[ERROR] No OmniMesh Node release for $OS/$ARCH." >&2; exit 1 ;;
esac
missing=()
for command in curl tar python3; do
  command -v "$command" >/dev/null 2>&1 || missing+=("$command")
done
if (("${#missing[@]}")); then
  echo "  Installing missing prerequisites: ${missing[*]}"
  if [[ "$(id -u)" -eq 0 ]]; then SUDO=(); else SUDO=(sudo); fi
  if command -v apt-get >/dev/null 2>&1; then
    "${SUDO[@]}" apt-get update
    "${SUDO[@]}" apt-get install -y curl tar python3
  elif command -v dnf >/dev/null 2>&1; then
    "${SUDO[@]}" dnf install -y curl tar python3
  elif command -v pacman >/dev/null 2>&1; then
    "${SUDO[@]}" pacman -Sy --noconfirm curl tar python
  elif command -v zypper >/dev/null 2>&1; then
    "${SUDO[@]}" zypper --non-interactive install curl tar python3
  else
    echo "[ERROR] Missing ${missing[*]}; install them with your distribution package manager." >&2
    exit 1
  fi
fi
if pgrep -x omnimesh-node >/dev/null 2>&1; then
  echo "[ERROR] OmniMesh Node is already running. Stop the existing node before starting another."
  exit 1
fi

echo
echo "  OmniMesh - Compute Node"
echo "  Fetching latest release metadata..."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

curl --fail --silent --show-error --location --retry 3 --retry-delay 1 \
  -H 'Accept: application/vnd.github+json' -H 'User-Agent: OmniMesh-Join/1.0' \
  "https://api.github.com/repos/$REPO/releases/latest" -o "$tmp/release.json"

python3 - "$tmp/release.json" "$ASSET" "$tmp/metadata" <<'PY'
import json, re, sys
with open(sys.argv[1], encoding="utf-8") as f:
    release = json.load(f)
tag = release.get("tag_name", "")
match = re.fullmatch(r"v?(\d+)\.(\d+)\.(\d+)", tag)
if not match or tuple(map(int, match.groups())) < (0, 2, 0):
    raise SystemExit(
        f"Latest release {tag or '(unknown)'} is legacy and cannot connect to secure Host protocol v2. "
        "Secure worker releases require v0.2.0 or newer. Refusing to install an incompatible binary."
    )
asset = next((a for a in release.get("assets", []) if a.get("name") == sys.argv[2]), None)
if not asset:
    raise SystemExit(f"Latest release {release.get('tag_name')} has no {sys.argv[2]} asset.")
digest = asset.get("digest", "")
if not re.fullmatch(r"sha256:[0-9a-fA-F]{64}", digest):
    raise SystemExit("GitHub release asset has no valid SHA-256 digest; refusing unverified download.")
url = asset.get("browser_download_url", "")
if not url.startswith("https://github.com/"):
    raise SystemExit("Unexpected release download URL; refusing download.")
with open(sys.argv[3], "w", encoding="utf-8") as f:
    f.write("\n".join([release.get("tag_name", "unknown"), url, digest.split(":", 1)[1].lower(), str(asset.get("size", 0))]))
PY

VERSION="$(sed -n '1p' "$tmp/metadata")"
URL="$(sed -n '2p' "$tmp/metadata")"
EXPECTED_SHA="$(sed -n '3p' "$tmp/metadata")"
EXPECTED_SIZE="$(sed -n '4p' "$tmp/metadata")"
if [[ -z "$VERSION" || -z "$URL" || -z "$EXPECTED_SHA" ]]; then
  echo "[ERROR] Could not read valid release metadata." >&2
  exit 1
fi

echo "  Downloading $VERSION..."
curl --fail --silent --show-error --location --retry 3 --retry-delay 1 \
  --user-agent "OmniMesh-Join/1.0" "$URL" -o "$tmp/package"
ACTUAL_SIZE="$(wc -c < "$tmp/package" | tr -d ' ')"
if [[ "$EXPECTED_SIZE" != "0" && "$ACTUAL_SIZE" != "$EXPECTED_SIZE" ]]; then
  echo "[ERROR] Downloaded archive size does not match release metadata." >&2
  exit 1
fi
ACTUAL_SHA="$(python3 - "$tmp/package" <<'PY'
import hashlib, sys
h = hashlib.sha256()
with open(sys.argv[1], "rb") as f:
    for block in iter(lambda: f.read(1024 * 1024), b""):
        h.update(block)
print(h.hexdigest())
PY
)"
if [[ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]]; then
  echo "[ERROR] SHA-256 verification failed; refusing to install." >&2
  exit 1
fi
echo "  [OK] Release archive SHA-256 verified."

mkdir "$tmp/extract"
tar -xzf "$tmp/package" -C "$tmp/extract"
NODE="$(find "$tmp/extract" -type f -name omnimesh-node -print -quit)"
[[ -n "$NODE" ]] || { echo "[ERROR] Verified archive did not contain omnimesh-node." >&2; exit 1; }

INSTALL_DIR="$HOME/.local/bin"
mkdir -p "$INSTALL_DIR"
install -m 0755 "$NODE" "$INSTALL_DIR/omnimesh-node"
echo "  [OK] OmniMesh Node $VERSION installed to $INSTALL_DIR."
if [[ ":$PATH:" != *":$INSTALL_DIR:"* ]]; then
  echo "  [NOTE] Add $INSTALL_DIR to PATH to run 'omnimesh-node' directly in future shells."
fi
echo "  Searching for a Host on the local network..."
echo "  Enter the 256-bit pairing secret displayed by your Host when prompted."
echo "  Keep this terminal open while the node is contributing compute."
exec "$INSTALL_DIR/omnimesh-node" node
