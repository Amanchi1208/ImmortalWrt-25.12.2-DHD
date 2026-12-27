#!/usr/bin/env bash
# Build the prebuilt payload consumed by immortalwrt/homelab-os/Makefile.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
src="$repo_root/homelab-os"
pkg="$repo_root/immortalwrt/homelab-os"
payload="$pkg/payload"

for command in node pnpm go; do
	command -v "$command" >/dev/null 2>&1 || {
		echo "build-package: missing $command in PATH" >&2
		exit 1
	}
done

node_major="$(node -p 'process.versions.node.split(".")[0]')"
if (( node_major < 26 )); then
	echo "build-package: Node.js 26 or newer is required (found $(node --version))" >&2
	exit 1
fi

echo "HomeLab OS payload: node $(node --version), pnpm $(pnpm --version), $(go version)"

cd "$src"
if [[ -n "${HOMELAB_PNPM_STORE_DIR:-}" ]]; then
	pnpm install --frozen-lockfile --config.node-linker=hoisted --store-dir "$HOMELAB_PNPM_STORE_DIR"
else
	pnpm install --frozen-lockfile --config.node-linker=hoisted
fi
pnpm build

rm -rf "$payload"
mkdir -p "$payload/usr/local/bin"
mkdir -p "$payload/usr/share/homelab-os"

(
	cd "$src/agent"
	CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
		go build -trimpath -ldflags="-s -w" \
		-o "$payload/usr/local/bin/homelab-agent" .
)
chmod 0755 "$payload/usr/local/bin/homelab-agent"

cp -a "$src/dist/." "$payload/usr/share/homelab-os/dist/"
install -m 0644 "$src/agent/site.example.json" "$payload/usr/share/homelab-os/site.example.json"
install -m 0644 "$pkg/README.md" "$payload/usr/share/homelab-os/README"

source_revision="$(git -C "$repo_root" rev-parse --short HEAD 2>/dev/null || echo unknown)"
{
	echo "source_revision=$source_revision"
	echo "homelab_version=$(node -p 'require("./package.json").version')"
	echo "node=$(node --version)"
	echo "go=$(go version)"
} > "$payload/usr/share/homelab-os/build-info"

case "$(uname -s)" in
	MINGW*|MSYS*|CYGWIN*) test -s "$payload/usr/local/bin/homelab-agent" ;;
	*) test -x "$payload/usr/local/bin/homelab-agent" ;;
esac
test -s "$payload/usr/share/homelab-os/dist/index.html"
test -s "$payload/usr/share/homelab-os/site.example.json"
test -s "$payload/usr/share/homelab-os/README"
file "$payload/usr/local/bin/homelab-agent"
ls -lh "$payload/usr/local/bin/homelab-agent" "$payload/usr/share/homelab-os/dist/index.html"
echo "HomeLab OS package payload is ready in $payload"
