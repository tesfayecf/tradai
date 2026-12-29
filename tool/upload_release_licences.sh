#!/usr/bin/env bash
# Attaches the licence texts and the notice to a release of our own models. See DEVELOP.md,
# "Licence files of our releases".
#
#   tool/upload_release_licences.sh [--dry-run | --upload] [TAG...]
#
# TAG is models-2 to models-6, asr-1 to asr-7, punct-1, lang-1 or lang-2 (all when
# none is given). It only prints what it would do unless --upload is given. It is additive: an asset that
# already exists in the release is left alone (never overwritten or deleted), and
# `gh release upload` is run without --clobber.
# The files are in tool/licences/: LICENSE-<name>.txt (verbatim, checked against SHA256SUMS) and
# <tag>/NOTICE.md; the assets are named LICENSE-<name>.txt and NOTICE.md. Needs `gh` logged in.
set -euo pipefail

REPO=${TRADAI_REPO:-tesfayecf/tradai}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
DIR=$ROOT/tool/licences

die() { echo "upload_release_licences.sh: $*" >&2; exit 1; }

# The licence texts each release carries: models-4 to models-6 have models under each.
licences_of() {
  case "$1" in
    models-2 | models-3 | punct-1 | lang-1 | lang-2) echo LICENSE-Apache-2.0.txt ;;
    asr-1 | asr-2 | asr-3 | asr-4 | asr-5 | asr-6 | asr-7) echo LICENSE-CC-BY-4.0.txt ;;
    models-4 | models-5 | models-6) echo LICENSE-Apache-2.0.txt LICENSE-CC-BY-4.0.txt ;;
    *) die "unknown release '$1' (expected models-2 to models-6, asr-1 to asr-7, punct-1, lang-1 or lang-2)" ;;
  esac
}

mode=dry-run
tags=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) mode=dry-run ;;
    --upload) mode=upload ;;
    -h | --help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option '$arg'" ;;
    *) tags+=("$arg") ;;
  esac
done
[ ${#tags[@]} -gt 0 ] || tags=(models-2 models-3 models-4 models-5 models-6 asr-1 asr-2 asr-3 asr-4 asr-5 asr-6 asr-7 punct-1 lang-1 lang-2)

command -v gh >/dev/null || die "gh is not installed"
(cd "$DIR" && sha256sum --check --quiet SHA256SUMS) || die "a licence text differs from tool/licences/SHA256SUMS"

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

echo "mode: $mode (repository $REPO)"
for tag in "${tags[@]}"; do
  read -r -a licences <<<"$(licences_of "$tag")"
  [ -f "$DIR/$tag/NOTICE.md" ] || die "missing $DIR/$tag/NOTICE.md"
  if ! existing=$(gh release view "$tag" --repo "$REPO" --json assets --jq '.assets[].name'); then
    die "cannot read the release $tag"
  fi
  mkdir -p "$stage/$tag"
  for licence in "${licences[@]}"; do
    cp "$DIR/$licence" "$stage/$tag/$licence"
  done
  cp "$DIR/$tag/NOTICE.md" "$stage/$tag/NOTICE.md"

  files=()
  for name in "${licences[@]}" NOTICE.md; do
    if printf '%s\n' "$existing" | grep -qxF "$name"; then
      echo "$tag: $name already in the release, left alone"
    else
      files+=("$stage/$tag/$name")
    fi
  done
  [ ${#files[@]} -gt 0 ] || continue

  if [ "$mode" = upload ]; then
    gh release upload "$tag" --repo "$REPO" "${files[@]}"
  else
    echo "$tag: would run: gh release upload $tag --repo $REPO ${files[*]##*/}"
  fi
done
[ "$mode" = upload ] || echo "dry run: nothing was uploaded; run with --upload to upload"
