#!/usr/bin/env bash
set -euo pipefail
REPO="PSP-YN/OmniMesh-Node"
OS="$(uname -s)"
ARCH="$(uname -m)"
case "$OS:$ARCH" in
  Linux:x86_64) ASSET="omnimesh-linux-x86_64.tar.gz" ;;
  Darwin:x86_64) ASSET="omnimesh-macos-x86_64.tar.gz" ;;
  Darwin:arm64|Darwin:aarch64) ASSET="omnimesh-macos-aarch64.tar.gz" ;;
  *) echo "No OmniMesh CLI release for $OS/$ARCH" >&2; exit 1 ;;
esac
command -v curl >/dev/null || { echo "curl is required" >&2; exit 1; }
command -v tar >/dev/null || { echo "tar is required" >&2; exit 1; }
release="$(curl -fsSL -H 'User-Agent: OmniMesh-Join' "https://api.github.com/repos/$REPO/releases/latest")"
url="$(printf '%s' "$release" | grep -oE '"browser_download_url": "[^"]+' | sed 's/.*": "//' | grep "/$ASSET$" | head -n1)"
[[ -n "$url" ]] || { echo "Latest release has no $ASSET. See https://github.com/$REPO/releases" >&2; exit 1; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL "$url" -o "$tmp/omnimesh.tar.gz"
tar -xzf "$tmp/omnimesh.tar.gz" -C "$tmp"
mkdir -p "$HOME/.local/bin"
install -m 0755 "$tmp/omnimesh-node" "$HOME/.local/bin/omnimesh-node"
echo "OmniMesh installed. Starting LAN discovery; keep this terminal open."
exec "$HOME/.local/bin/omnimesh-node" node
