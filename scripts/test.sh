#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# With only the Command Line Tools installed, swift-testing's macro plugin is not on the default path.
extra=()
developer_dir="$(xcode-select -p 2>/dev/null || true)"
plugin_dir="$developer_dir/usr/lib/swift/host/plugins/testing"
if [[ "$developer_dir" == *CommandLineTools* && -d "$plugin_dir" ]]; then
  extra+=(-Xswiftc -plugin-path -Xswiftc "$plugin_dir")
fi

exec swift test ${extra[@]+"${extra[@]}"} "$@"
