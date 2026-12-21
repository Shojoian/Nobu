#!/usr/bin/env bash
# Runs the extension host's CLI against a CloudStream repository: lists it, installs plugins (from the
# JVM build and, with dex2jar, from the .cs3), then browses, searches, opens a title and asks for an
# episode's videos with each source. Prints a Markdown report.
set -u
HOST="$1"; shift
DATA="$(mktemp -d)"
run() { timeout 240 "$HOST" --data "$DATA" "$@" 2>>"$DATA/stderr.log"; }
section() { echo; echo "## $*"; echo; }
show() { echo '```'; head -c "${2:-2500}" <<<"$1"; echo; echo '```'; }

for REPO in "$@"; do
section "repo $REPO"
out="$(run repo url="$REPO")"; show "$out" 1500
pkgs="$(jq -r '.extensions[]?.packageName' <<<"$out" 2>/dev/null)"
echo "Packages: $(echo $pkgs)"

for pkg in $pkgs; do
  for mode in jar dex2jar; do
    section "$pkg ($mode)"
    extra=(); [ "$mode" = dex2jar ] && extra=(dex2jar=true)
    out="$(run install repo="$REPO" package="$pkg" trust=true "${extra[@]}")"; show "$out" 600
    srcs="$(run sources package="$pkg")"; show "$srcs" 800
    for id in $(jq -r '.[]?.id' <<<"$srcs" 2>/dev/null); do
      echo "### source $id"
      pop="$(run popular source="$id")"; echo "popular: $(jq -r '[.entries|length, .hasNextPage]|@tsv' <<<"$pop" 2>/dev/null || echo fail)"; show "$pop" 700
      srch="$(run search source="$id" query=nature)"; echo "search: $(jq -r '.entries|length' <<<"$srch" 2>/dev/null || echo fail)"; show "$srch" 500
      url="$(jq -r '.entries[0].url // empty' <<<"$pop" 2>/dev/null)"
      [ -z "$url" ] && url="$(jq -r '.entries[0].url // empty' <<<"$srch" 2>/dev/null)"
      [ -z "$url" ] && continue
      det="$(run details source="$id" url="$url")"; show "$det" 800
      eps="$(run episodes source="$id" url="$url")"; echo "episodes: $(jq -r 'length' <<<"$eps" 2>/dev/null || echo fail)"; show "$eps" 800
      ep="$(jq -r '.[-1].url // empty' <<<"$eps" 2>/dev/null)"
      [ -z "$ep" ] && continue
      vids="$(run videos source="$id" url="$ep")"; echo "videos: $(jq -r '[.[]?.videos|length]|add' <<<"$vids" 2>/dev/null || echo fail)"; show "$vids" 1500
    done
    [ "$mode" = jar ] && run uninstall package="$pkg" >/dev/null
  done
done
done

section "stderr (last lines)"
echo '```'; grep -v "^\s*at \|^DEBUG\|^INFO\|kotlin-logging" "$DATA/stderr.log" | tail -80; echo '```'
