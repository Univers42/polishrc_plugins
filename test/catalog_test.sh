#!/bin/sh
# test/catalog_test.sh — every plugin in the catalog, installed and loaded
# together in a throwaway home, the way `install.sh --plugins <all>` does it.
#
#   sh test/catalog_test.sh            needs polish on PATH and the network
#
# What it proves: each pinned URL still downloads, the wrappers generate,
# and the whole set loads at once with NOTHING on stderr -- a plugin that
# warns at startup prints that warning in every new terminal. The shell
# exiting partway (z.sh once died on zsh-only code it was steered into) shows
# up as the LOADED marker missing.
#
# The framework's exported HX_* variables would point the load back at the
# real ~/.polish, so they are cleared.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'command rm -rf "$T"' EXIT
FAIL=0

check() {
	if [ "$1" = "$2" ]; then printf '  pass %s\n' "$3"
	else printf '  FAIL %s: expected [%s], got [%s]\n' "$3" "$1" "$2"; FAIL=1; fi
}

ALL="$(grep -v '^#' "$ROOT/plugins/catalog.tsv" | cut -f1 | tr '\n' ' ')"
N="$(printf '%s\n' $ALL | grep -c .)"
sh "$ROOT/install.sh" --home "$T" --plugins "$ALL" >/dev/null 2>"$T/install.err" \
	|| { cat "$T/install.err"; exit 1; }
check "" "$(cat "$T/install.err")" "install.sh fetches all $N plugins quietly"
check "$N" "$(find "$T/.polish/plugins" -name plugin.hsh | wc -l | tr -d ' ')" \
	"one wrapper per catalog entry"

mkdir -p "$T/repo"
git -C "$T/repo" init -q
out="$(cd "$T/repo" && env -u HX_HOME -u HX_CONF -u HX_STATE -u HX_PLUGIN_DIR \
	HOME="$T" HX_FORCE=1 HELLISH_NO_UPDATE_CHECK=1 HELLISH_BANNER=0 \
	polish -c '. "$HOME/.polishrc"
		echo LOADED "${#HX_ERRORS[@]}"
		for f in git_current_branch encode64 cpv groot hx_mem_mb; do
			type "$f" >/dev/null 2>&1 && echo "has $f"
		done' 2>"$T/load.err")" || true
check "" "$(cat "$T/load.err")" "loading everything prints nothing on stderr"
check "LOADED 0" "$(printf '%s\n' "$out" | grep '^LOADED')" \
	"the rc finishes with no recorded module errors"
for f in git_current_branch encode64 cpv groot hx_mem_mb; do
	check "has $f" "$(printf '%s\n' "$out" | grep -x "has $f" || true)" "$f is defined"
done

exit "$FAIL"
