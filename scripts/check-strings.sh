#!/bin/zsh
# Fails when the app shows text the string catalogs don't translate. Command-line builds
# never add new keys to a catalog (only Xcode's editor does), so a new label stayed
# English in every language (the Mac Settings "General" tab, build 26).
# Run after building both schemes into .build/DerivedData.
set -euo pipefail
here=${0:A:h:h}
cd $here
scratch=$(mktemp -d)
trap 'rm -rf $scratch' EXIT
built=.build/DerivedData/Build/Intermediates.noindex/Facets.build
fail=0
# Each platform on its own: the iOS and Mac builds write files of the same name, and the
# last one synced wins, so a Mac-only label would hide behind its iOS twin.
for catalog in Facets/Resources/Localizable.xcstrings FacetsPreview/Localizable.xcstrings; do
    [[ $catalog == Facets/* ]] && target=Facets || target=FacetsPreview
    for build in Debug-iphonesimulator/$target Debug/${target}Mac; do
        data=(${(f)"$(find $built/$build.build -name '*.stringsdata' 2>/dev/null || true)"})
        (( ${#data} )) || { echo "No built strings in $build: build both schemes first." >&2; exit 1; }
        # The copy keeps its name: the sync matches string tables by file name.
        cp $catalog $scratch/${catalog:t}
        xcrun xcstringstool sync $scratch/${catalog:t} --stringsdata $data >/dev/null 2>&1
        python3 - $scratch/${catalog:t} "$catalog (${build:t})" <<'PY' || fail=1
import json, sys
synced = json.load(open(sys.argv[1]))["strings"]
missing = []
for key, entry in synced.items():
    if not key.strip() or entry.get("extractionState") == "stale" or entry.get("shouldTranslate") is False:
        continue
    have = entry.get("localizations", {})
    gaps = [l for l in ("de", "fr", "es", "ja")
            if not have.get(l, {}).get("stringUnit", {}).get("value") and not have.get(l, {}).get("variations")]
    if gaps:
        missing.append(f"  {key!r}: no {', '.join(gaps)}")
    # Files are "verschoben" in German; "bewegen" is for moving the camera (build 26).
    de = have.get("de", {}).get("stringUnit", {}).get("value", "")
    if "eweg" in de and "zoom" not in key:  # the zoom hints move the camera
        missing.append(f"  {key!r}: German says bewegen; files are verschoben")
if missing:
    print(f"{sys.argv[2]}: untranslated text\n" + "\n".join(missing))
    sys.exit(1)
PY
    done
done
(( fail == 0 )) && echo "Every string is translated."
exit $fail
