#!/bin/sh
# test/fetch_plugin_test.sh — the wrapper hx-fetch-plugin generates.
#
#   sh test/fetch_plugin_test.sh
#
# Fetches from a file:// stub through a throwaway catalog, so it needs no
# network. The dirhistory case pins the fix for plain Up/Down changing
# directory in Terminal.app: the wrapper must give ^[[A/^[[B back to history,
# and only for that plugin.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'command rm -rf "$WORK"' EXIT
FAIL=0

mkdir -p "$WORK/fw/bin" "$WORK/fw/plugins" "$WORK/home/.polish/plugins"
command cp "$ROOT/bin/hx-fetch-plugin" "$WORK/fw/bin/"
printf 'true\n' > "$WORK/dirhistory.plugin.zsh"
printf 'true\n' > "$WORK/sudo.plugin.zsh"
printf 'omz-dirhistory\tzsh\tfile://%s/dirhistory.plugin.zsh\ton\td\n' \
	"$WORK" > "$WORK/fw/plugins/catalog.tsv"
printf 'omz-sudo\tzsh\tfile://%s/sudo.plugin.zsh\ton\ts\n' \
	"$WORK" >> "$WORK/fw/plugins/catalog.tsv"
printf 'lib.zsh\n' > "$WORK/lib.zsh"
printf 'main.plugin.zsh\n' > "$WORK/main.plugin.zsh"
printf 'multi\tzsh\tfile://%s/lib.zsh file://%s/main.plugin.zsh\toff\tm\n' \
	"$WORK" "$WORK" >> "$WORK/fw/plugins/catalog.tsv"
printf 'broken\tzsh\tfile://%s/sudo.plugin.zsh file://%s/missing.zsh\toff\tb\n' \
	"$WORK" "$WORK" >> "$WORK/fw/plugins/catalog.tsv"

check() {
	if [ "$1" = "$2" ]; then printf '  pass %s\n' "$3"
	else printf '  FAIL %s: expected %s, got %s\n' "$3" "$1" "$2"; FAIL=1; fi
}

HX_HOME='' sh "$WORK/fw/bin/hx-fetch-plugin" omz-dirhistory \
	--home "$WORK/home" >/dev/null
HX_HOME='' sh "$WORK/fw/bin/hx-fetch-plugin" omz-sudo \
	--home "$WORK/home" >/dev/null
DIRW="$WORK/home/.polish/plugins/omz-dirhistory/plugin.hsh"
SUDOW="$WORK/home/.polish/plugins/omz-sudo/plugin.hsh"

check 1 "$(grep -c "bindkey '^\[\[A' up-line-or-history" "$DIRW")" \
	"dirhistory: Up goes back to history"
check 1 "$(grep -c "bindkey '^\[\[B' down-line-or-history" "$DIRW")" \
	"dirhistory: Down goes back to history"
src_line="$(grep -n '^\. ' "$DIRW" | cut -d: -f1)"
bind_line="$(grep -n bindkey "$DIRW" | head -1 | cut -d: -f1)"
check yes "$([ "$src_line" -lt "$bind_line" ] && echo yes || echo no)" \
	"dirhistory: rebinding comes after the plugin is sourced"
check 0 "$(grep -c bindkey "$SUDOW" || true)" \
	"other plugins: arrows untouched"
sh -n "$DIRW" && check 0 0 "dirhistory wrapper parses"

# Several URLs: every file fetched, sourced in catalog order.
HX_HOME='' sh "$WORK/fw/bin/hx-fetch-plugin" multi --home "$WORK/home" >/dev/null
MULTIW="$WORK/home/.polish/plugins/multi/plugin.hsh"
check "lib.zsh main.plugin.zsh" \
	"$(sed -n 's|^\. "\$HX_PLUGIN_DIR/multi/\(.*\)"$|\1|p' "$MULTIW" | tr '\n' ' ' | sed 's/ $//')" \
	"multi-file plugin: both files sourced, in order"

# One URL failing: nothing installed, and an existing install is left alone.
mkdir -p "$WORK/home/.polish/plugins/broken"
printf 'old\n' > "$WORK/home/.polish/plugins/broken/plugin.hsh"
if HX_HOME='' sh "$WORK/fw/bin/hx-fetch-plugin" broken --home "$WORK/home" >/dev/null 2>&1
then check fails succeeded "a missing URL fails the fetch"
else check 1 1 "a missing URL fails the fetch"; fi
check "old" "$(cat "$WORK/home/.polish/plugins/broken/plugin.hsh")" \
	"a failed fetch leaves the existing install untouched"
check "" "$(ls "$WORK/home/.polish/plugins/broken" | grep -v plugin.hsh || true)" \
	"a failed fetch leaves no partial files"

exit "$FAIL"
