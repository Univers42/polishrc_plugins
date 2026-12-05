#!/bin/sh
# test/catalog_doc_test.sh — docs/catalog.md matches plugins/catalog.tsv,
# and hxp's catalog commands answer from the same file.
#
#   sh test/catalog_doc_test.sh        needs polish on PATH; no network
#
# Regenerate the page with: sh bin/hx-catalog-md > docs/catalog.md
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'command rm -rf "$T"' EXIT
FAIL=0
check() {
	if [ "$1" = "$2" ]; then printf '  pass %s\n' "$3"
	else printf '  FAIL %s: expected [%s], got [%s]\n' "$3" "$1" "$2"; FAIL=1; fi
}

sh "$ROOT/bin/hx-catalog-md" > "$T/catalog.md"
if cmp -s "$T/catalog.md" "$ROOT/docs/catalog.md"; then check 0 0 "docs/catalog.md is current"
else diff "$ROOT/docs/catalog.md" "$T/catalog.md" | head -20
	check current stale "docs/catalog.md is current (sh bin/hx-catalog-md > docs/catalog.md)"; fi
N="$(grep -v '^#' "$ROOT/plugins/catalog.tsv" | grep -c .)"
check "$N" "$(grep -c '^| `' "$ROOT/docs/catalog.md")" "one table row per catalog entry"

# A description holding a pipe must not split its table row.
printf 'p\tsh\thttps://x/y.sh\toff\ta | b\n' > "$T/pipe.tsv"
check '| `p` | sh |  | a \| b | https://x/y.sh |' \
	"$(sh "$ROOT/bin/hx-catalog-md" "$T/pipe.tsv" | grep '^| `p`')" "a | in a description is escaped"

sh "$ROOT/install.sh" --home "$T" --plugins none >/dev/null 2>&1
run() {
	(cd "$T" && env -u HX_HOME -u HX_CONF -u HX_STATE -u HX_PLUGIN_DIR \
		HOME="$T" HX_FORCE=1 HELLISH_NO_UPDATE_CHECK=1 HELLISH_BANNER=0 NO_COLOR=1 \
		polish -c ". \"\$HOME/.polishrc\"; $1" 2>&1)
}
check 1 "$(run 'hxp search EXTRACT archive' | grep -c 'omz-extract')" \
	"hxp search: case-insensitive, every word must match"
check 0 "$(run 'hxp search extract zzzz' | grep -c 'omz-extract' || true)" \
	"hxp search: a word that matches nothing excludes the entry"
run 'hxp search nothingmatchesthis >/dev/null 2>&1; echo rc=$?' > "$T/out"
check rc=1 "$(tail -1 "$T/out")" "hxp search with no hit fails"
out="$(run 'hxp info omz-extract')"
check 1 "$(printf '%s\n' "$out" | grep -c 'not installed')" "hxp info explains an uninstalled catalog plugin"
check 1 "$(printf '%s\n' "$out" | grep -c 'raw.githubusercontent.com/ohmyzsh')" "hxp info shows its pinned source"
run 'hxp info nosuchplugin >/dev/null 2>&1; echo rc=$?' > "$T/out"
check rc=1 "$(tail -1 "$T/out")" "hxp info on an unknown name fails"

# Several names at once: a bad one is reported, the others still install.
printf 'true\n' > "$T/a.sh"; printf 'true\n' > "$T/b.sh"
printf 'stub-a\tsh\tfile://%s/a.sh\toff\ta\nstub-b\tsh\tfile://%s/b.sh\toff\tb\n' \
	"$T" "$T" >> "$T/.polish/plugins/catalog.tsv"
run 'hxp install stub-a nosuch stub-b >/dev/null 2>&1; echo rc=$?' > "$T/out"
check rc=1 "$(tail -1 "$T/out")" "hxp install: one bad name fails the command"
check "yes yes" "$([ -f "$T/.polish/plugins/stub-a/plugin.hsh" ] && echo yes) $([ -f "$T/.polish/plugins/stub-b/plugin.hsh" ] && echo yes)" \
	"hxp install: the names around the bad one are installed"

exit "$FAIL"
