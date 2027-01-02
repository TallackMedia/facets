#!/bin/zsh
# Takes the Mac's App Store pictures into .build/store-shots/*.png, in the background:
# the app pictures its own window (Facets/App/StoreShots.swift). Nothing is uploaded.
#
#   scripts/store-shots.sh                         on this Mac (1440 x 900 unless its screen is Retina)
#   SHOTS_HOST=<ssh host> scripts/store-shots.sh   on another Mac, whose screen is Retina
#                                                  (2880 x 1800); only the built copy goes there
#   SHOTS_ONLY=<regex>                             only pictures whose name matches
#
# The library is only the free sample models (tools/samples). The copy has an app id of its
# own, its own sandbox and no iCloud, so the owner's library and settings are out of its
# reach; the app checks that itself and quits otherwise.
set -euo pipefail
cd "$(dirname "$0")/.."
ID=com.example.facets.storeshots
# /private/tmp/facets-shots is the only folder outside its sandbox the copy may use.
WORK=/private/tmp/facets-shots
OUT=.build/store-shots TOOLS=.build/sweep/tools HOST=${SHOTS_HOST:-} ONLY=${SHOTS_ONLY:-.}
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
if pgrep -fl xcodebuild | grep -q "Facets.xcodeproj"; then
    echo "A build of this project is running; try again when it's done." >&2; exit 1
fi

at() { if [[ -n $HOST ]]; then ssh -o ConnectTimeout=10 $HOST "${(j: :)${(qq)@}}"; else "$@"; fi } # there, or here
turn="" placed="" local_work=$(mktemp -d)
stop_copy() { at pkill -f "^/private/tmp/facets-shots/Facets.app/Contents/MacOS/Facets" || true; }
cleanup() {
    if [[ -n $placed ]]; then
        stop_copy
        # The copy empties its own sandbox; macOS keeps the folder itself from everyone else.
        at perl -e 'alarm shift; exec @ARGV' 20 open -W -g -n --env FACETS_SHOT=clean $WORK/Facets.app || true
        at $LSREGISTER -u $WORK/Facets.app || true
        at rm -rf /private/tmp/facets-shots || true
    fi
    [[ -z $turn ]] || at rmdir /tmp/air-turn || true
    rm -rf "${local_work:?}"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# name | appearance | window title | the app's settings (FacetsApp.swift)
shots=(
    "01-benchy|dark|3DBenchy two-colour|FACETS_OPEN=3DBenchy two-colour.3mf"
    "02-library|dark|Library|FACETS_TAB=library"
    "03-plates|dark|Two-plate project|FACETS_OPEN=Two-plate project.3mf|FACETS_PLATE=2"
    "04-section|dark|3DBenchy two-colour|FACETS_OPEN=3DBenchy two-colour.3mf|FACETS_TOOL=section"
    "05-info|dark|3DBenchy two-colour|FACETS_OPEN=3DBenchy two-colour.3mf|FACETS_INFO=1"
    "06-light|light|3DBenchy two-colour|FACETS_OPEN=3DBenchy two-colour.3mf"
)

echo "Building..."
xcodegen generate --quiet
products=.build/DerivedData/Build/Products/Debug
# Unsigned, then signed below: a development signature would tie it to the real app's iCloud.
xcodebuild -project Facets.xcodeproj -scheme FacetsMac -derivedDataPath .build/DerivedData \
    FACETS_BUNDLE_ID=$ID CODE_SIGNING_ALLOWED=NO build -quiet 2>&1 | grep -v appintentsmetadataprocessor || true
[[ -d $products/Facets.app ]] || { echo "The Mac build failed." >&2; exit 1; }
copy=$local_work/Facets.app
ditto $products/Facets.app $copy
# The next build must not find this one: Xcode won't sign its extensions again.
$LSREGISTER -u $PWD/$products/Facets.app || true
rm -rf .build/DerivedData/Build/Products/Debug
rm -rf "${copy:?}/Contents/PlugIns" # its Quick Look extensions would take over from the installed app's
python3 tools/samples/build_review_samples.py Facets/Resources/Samples/3DBenchy.3mf $local_work/samples.zip
ditto -x -k $local_work/samples.zip $local_work/samples
mkdir $copy/Contents/Resources/StoreSamples
for sample in "3DBenchy.stl" "3DBenchy two-colour.3mf" "Two-plate project.3mf" "Standing plate.stl" "More models"; do
    ditto "$local_work/samples/Facets sample files/$sample" "$copy/Contents/Resources/StoreSamples/$sample"
done
/usr/libexec/PlistBuddy -c "Delete :NSUbiquitousContainers" -c "Delete :CFBundleDocumentTypes" $copy/Contents/Info.plist
cat > $local_work/shots.entitlements <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.temporary-exception.files.absolute-path.read-write</key><array><string>$WORK/</string></array>
</dict></plist>
PLIST
codesign --force --deep --sign - --entitlements $local_work/shots.entitlements $copy
[[ $(defaults read $copy/Contents/Info CFBundleIdentifier) == $ID ]] || { echo "The copy has the wrong app id." >&2; exit 1; }
if codesign -d --entitlements - --xml $copy 2>/dev/null | grep -qi "icloud\|ubiquity"; then echo "The copy can reach iCloud: stopping." >&2; exit 1; fi

if [[ -n $HOST ]]; then
    # The other Mac's shared turn: one job at a time, across projects.
    at zsh -c 'for i in {1..90}; do mkdir /tmp/air-turn 2>/dev/null && exit 0; sleep 20; done; exit 1' || { echo "$HOST: not reachable, or another job has it" >&2; exit 1; }
    turn=1
fi
at mkdir $WORK || { echo "$WORK is already there: another run?" >&2; exit 1; }
placed=1
if [[ -n $HOST ]]; then rsync -a $copy $HOST:$WORK/; else ditto $copy $WORK/Facets.app; fi

mkdir -p $OUT $TOOLS
[[ $TOOLS/frame -nt scripts/sweep/frame.swift ]] || swiftc -O -o $TOOLS/frame scripts/sweep/frame.swift
failed=()
for entry in $shots; do
    parts=("${(@s:|:)entry}") name=$parts[1]
    [[ $name =~ $ONLY ]] || continue
    vars=(--env FACETS_BACKGROUND=1 --env FACETS_TIPS=0 --env FACETS_BED=bambu-p1s --env FACETS_APPEARANCE=$parts[2]
          --env "FACETS_SHOT_TITLE=$parts[3]" --env FACETS_SHOT=$WORK/$name.png)
    for setting in "${(@)parts[4,-1]}"; do vars+=(--env "$setting"); done
    # -W: until the app quits, which it does by itself once the picture is written.
    # AppleReduceDesktopTinting: no colour from that Mac's wallpaper in the window, for this copy only.
    at perl -e 'alarm shift; exec @ARGV' 60 open -W -g -n $vars $WORK/Facets.app --args -ApplePersistenceIgnoreState YES -viewer.hintStage 2 -AppleReduceDesktopTinting YES || true
    stop_copy
    if ! at cat $WORK/$name.png > $local_work/raw.png 2>/dev/null; then
        echo "$name: no picture. $(at cat $WORK/$name.png.txt 2>/dev/null)" >&2; failed+=($name); continue
    fi
    # The window is 1180 points wide: more pixels than that is a Retina screen.
    size=(1440 900)
    (( $(sips -g pixelWidth $local_work/raw.png | awk '/pixelWidth/{print $2}') > 1440 )) && size=(2880 1800)
    $TOOLS/frame $local_work/raw.png $OUT/$name.png $size && echo "$OUT/$name.png $size" || failed+=($name)
done
(( ! ${#failed} )) || { echo "Failed: $failed" >&2; exit 1; }
