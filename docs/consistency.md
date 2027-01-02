# Keeping Facets consistent

One job, one piece: every job a person sees is built once and used everywhere, so
screens and platforms can't drift apart. Checks fail the build when someone goes
around a piece, and every screen is looked at before a build goes out.

## The rules

- Build only from the pieces in DESIGN.md's [Shared pieces](../DESIGN.md#shared-pieces) table. If none fits, extend one or add a new one to the table, with a source rule that bans the hand-built form, and replace every copy in the same change.
- Every size, radius, spacing, timing and glyph comes from the tokens (`Shared/Tokens.swift`, `Facets/UI/Symbols.swift`).
- Platform and appearance differences live inside the shared piece, never in a screen.
- A bug is a pattern: search for the same mistake elsewhere, fix all of it, and add the check that would have caught it (a row below).
- Check each fix on the platform it was reported on. Never call something fixed because the code looks right.
- Never take focus on the owner's Mac to check something; capture in the background.

## Where things live

| What | Where |
|---|---|
| The design map | DESIGN.md, "Shared pieces" |
| Tokens and glyphs | `Shared/Tokens.swift`, `Facets/UI/Symbols.swift` |
| Source rules (hand-built forms fail; `// rule-ok: <reason>` opts a line out) | `FacetsTests/SourceRulesTests.swift` |
| Design-map drift (every named piece exists, every shared file is mapped) | `FacetsTests/DesignMapTests.swift` |
| Visual sweep (every screen, iPhone, iPad and Mac, and iPhone Duo with `duo`, light and dark, into contact sheets) | `scripts/sweep.sh`, output in `.build/sweep/` |
| Direct ways into each screen (DEBUG launch settings) | listed in `Facets/App/FacetsApp.swift` (`openFromLaunchEnvironment`) |
| The Mac's App Store pictures (free sample models only, never the owner's library) | `scripts/store-shots.sh`, output in `.build/store-shots/`; `SHOTS_HOST=<ssh host>` takes them on a Mac with a Retina screen |
| Clearing a finished round (derived data, sweep captures) | `scripts/housekeeping.sh` |

## Before any build goes out

1. All tests: `xcodebuild -scheme FacetsMac -derivedDataPath .build/DerivedData test` and, after a MeshKit change, `swift test` in `Packages/MeshKit`.
2. Both builds: the `Facets` scheme for iOS and `FacetsMac`.
3. Translations: `scripts/check-strings.sh` after both builds (new text and German wording).
4. The sweep: `scripts/sweep.sh` (quit Facets on the Mac first, or run `scripts/sweep.sh iphone ipad`).
5. Look at each picture in `.build/sweep/<platform>/<appearance>/` by itself, at full size, next to a similar screen. Say first what it should look like, and have the table below in hand. A picture that differs from the app is a broken check: open the real screen before the build goes out. The sweep opens screens by DEBUG settings and touches nothing, so it is a first look, never proof. Fix what it shows in one batch; confirm with at most one more sweep.
6. Use the app: what changed in this build, plus the core below, in 30 minutes at most. Reach each screen as a person does, and record and step through whatever moves. Something joins the core only when something leaves it. On the Mac, never take focus; where the real route can't be driven that way, say it wasn't checked.
   1. Long-press a card, then drag it: from the menu and without it, onto a folder and back on its own page.
   2. Every item of a card's menu, and the delete question.
   3. Grid and list; on the Mac, select several in each.
   4. A subfolder and an empty folder.
   5. Search with results, and Recents with items.
   6. Settings and About, scrolled to the end.
   7. Open a model; turn, zoom and fit it.
   8. Measure, Lay Flat and Section, with a hit and a miss.
   9. A file that won't open.
   10. Quick Look from Files, light and dark.
   11. The device turned, with a model open.
   12. The largest text, in the library and the viewer.
7. `scripts/housekeeping.sh` once the round is done.

## Kinds of bug and their checks

| Kind of bug | Reports | Check |
|---|---|---|
| A list row built by hand (the row picture duplicated, line limits and VoiceOver differing per list) | Batch 2 review | `ThumbnailRow` / `RowThumbnail`; source rules ban the hand-built forms |
| Whole-list actions as loose toolbar pills in Mac Settings | Batch 2 review | `.listActions(shown:leading:trailing:)` |
| Untranslated titles (text built in code that skipped the catalog) | Batch 2 review | `String(localized:)` as whole sentences; MeshKit names through `localizedTitle` |
| A caption truncated beside Restore in German or Spanish | Batch 3 review | `ThumbnailRow` gives every caption two lines (three at accessibility sizes) |
| A tip showing a different glyph from its control | Batch 3 review | Tips use the control's `Symbol` constant |
| Two plate bars in Quick Look drifting (corner, font, button size) | Batch 3 review | One `PlateSteps`/`PlateStepping`, each platform only draws it |
| Quick Look limits and format checks kept twice | Batch 3 review | `QuickLookLimits`, `ModelLoader.isZip(at:)`; `SharedValuesTests` |
| Quick Look showing only the system's file card for a large 3MF on a 4 GB iPad (out of memory mid-load) | Build 19, iPad mini | `QuickLookLimits.estimatedPeak` against the memory left, `PreviewContent`'s fallback; `SharedValuesTests.quickLookEstimateCoversMeasuredPeaks` |
| A 3MF's picture decoded once per extension | Build 19 fix | `ThreeMFReader.thumbnailImage(at:)`; `SourceRulesTests.packagePicturesComeFromMeshKit` |
| Two definitions of Filament Orange, two hex-to-linear paths | Batch 3 review | `RenderAppearance.linearColor(hex:)`; `SharedValuesTests.defaultOrangeIsFilamentOrange` |
| Typed-in sizes, curves and glyph names | Batch 2 audit | `SourceRulesTests` (`sizesAreTokens`, `animationsAreTokens`, `symbolsComeFromSymbols`) |
| The design map naming pieces that no longer exist | Batch 3 | `DesignMapTests` |
| Mac sheet with no size (Move showed no folders; the printer list ran off the window, ungrouped) | Batch 3 sweep | `.sheetSize()`; `SourceRulesTests.sheetsAreSized`; the Mac sweep |
| Dragging a library card onto a folder imported a copy into the folder on screen ("Kako 2", "Kako 3"…) | Build 20, Mac | `FileLibrary.dropMoves`: library files dropped anywhere move, never import; folder cards and rows take drops; `.dropHighlight`; `FileLibraryTests.dropsOfLibraryFilesMoveOnlyWhereTheyCan`, `SourceRulesTests.dropOutlinesComeFromDropHighlight` |
| Turned from portrait to landscape, the iPhone viewer kept the portrait zoom (model fit to height, much smaller); the iPad inspector refit late with an out-and-back pulse, and in portrait lay over the model without moving it | Build 21, iPhone and iPad | `ModelCanvasView.keepZoom`: a new canvas shape keeps the zoom relative to a fit; `trailingObscured` moves the model clear of an overlaid inspector; `CanvasFramingTests.newShapeKeepsTheFit` |
| Turning the device or opening Info, the model shrank for a moment before gliding to its new size: the first frame drew the old zoom at the new height, and a glide begun during the inspector's layout lost its first frames | Build 22, iPad and iPhone | `ModelCanvasView.keepZoom` starts from the same size on screen; glides start their clock at the first frame; `CanvasFramingTests.newShapeGlidesFromTheSameSizeOnScreen`; checked frame by frame in simulator recordings |
| A subfolder opened with its title small, as if scrolled, and the "Move to …" chip then sat over the first cards | Build 23, iPad (also in 1.2) | `FolderView.content` shows no scroll view until the folder is listed: an empty scroll view on the first frame made the bar collapse its large title; checked in the iPad simulator |
| Dragging a card inside a folder outlined the whole page, though dropping it there does nothing | Build 23, iPad | `.tracksLocalDrag(_:)`: on iOS 27 a drag that began in Facets doesn't outline the page (iOS 26 can't tell, so it still does); checked with a simulator drag |
| The page's drop outline crossed the tops of the first cards (and the My Models / Browse switch) | Build 23, iPad | `dropHighlight` sits 4 pt in from the page and `LibraryCard.outlineRoom` leaves room above the first row on every platform; checked in the iPad simulator with the outline forced on |
| Moving several items where one failed left the moved ones listed in the old folder; Mac Delete All could purge an item deleted in another window while its dialog was open | 19 Nov review | `FileLibrary.move` bumps `revision` even when it throws (`FileLibraryTests.moveThatFailsPartWayStillRefreshesTheList`); Recently Deleted purges the items it had when Delete All was tapped |
| Recently Deleted's Delete All asked in a bubble pointing at blank space, and said "They can't be restored" for one item | Build 24, iPhone | `.confirmAlert(...)`, a centred alert, for every delete or clear question (Delete All, Delete Now, the library's Delete, Recents › Clear), worded for one or many; `SourceRulesTests.deleteQuestionsComeFromConfirmAlert`; checked on iPhone |
| Long-pressing a folder card lifted a large blank white card above the menu | Build 24, iPhone (also in 1.2) | `.libraryCardActions(_:menu:)`: the menu shows the card's own picture at the card's size, models and folders alike; seen on an iPad simulator recording |
| Quick Look from Files: the model dropped in size after the system's zoom from the thumbnail, then jumped down as the bar turned solid | Owner's recording, build 23, iPad mini | The preview frames at the thumbnail's fill (`ModelSnapshotter.fill`) and draws in the safe area, which is where Quick Look then shrinks the window; measured frame by frame in simulator recordings |
| Some large Bambu 3MFs showed a blank file card in Quick Look instead of their picture | 19 Nov, a 37 MB planter on iPad | `QuickLookLimits.check` treats a model entry past the inflate cap as too large; `SharedValuesTests.quickLookRefusesAnEntryPastTheInflateCap` |
| The "Move to ‹parent›" chip sat over the first row of cards while dragging in a subfolder | Owner, builds 23 and 25, iPad mini | The chip floats at the bottom, above the tab bar, where the library's tips sit; checked with a simulated drag on iPhone |
| Quick Look showed "Loading…" for a second or more on larger files after the system's zoom from the thumbnail | Owner's recording, iPad mini | `PreviewContent.prepare` shows the system's own thumbnail at once (it's cached: 35 ms in the simulator) and fades the model in over it; the canvas centres the model's outline as thumbnails do (`recenters`), so the two line up; checked in iPhone simulator recordings |
| Dragging a card inside the library showed the green copy "+" though the drop moves it | Owner's screenshots, builds 23 and 25 | `.movesLocalDrops(to:root:)` on the page, the folder cards and the "Move to …" chip: a drag that began in Facets proposes a move (iOS 27, macOS 26); checked with a simulated drag on iPhone |
| Opening a model from the library: the card's picture zoomed up, then gave way to an "Opening…" pill until the model loaded | 20 Nov sweep, iPhone | The viewer shows the library's picture where the model will be (sized by `ModelCanvasView.defaultFill` against `ModelSnapshotter.fill`) and fades the model in over it; "Opening…" waits `Motion.spinnerDelay` so it never flashes; checked in iPhone simulator recordings |
| The Printer Bed sheet over the viewer showed the model through its glass as an orange smear behind the list | 20 Nov sweep, iPad and iPhone | Every sheet has a solid background (`sheetSize()`; the Move sheet smeared the cards behind it too), and on iPhone the model moves above it as it does for Info (`obscuredBySheet`), so picking a printer shows its bed; checked with the sweep in light and dark |
| The screen sweep missed screens: the light Move sheet opened on Browse, the tip screens were empty once the tour was seen, and Mac sheets couldn't be captured | 20 Nov sweep | Move runs before Browse; tip screens use FACETS_TIPS=reset (simulators only); a Mac sheet falls back to `scripts/sweep/capture-app`, which needs Screen Recording permission |
| Faults in motion, under a finger or behind a menu got past the sweep, and its contact sheets were too small to show the rest | Owner, 1 Jan | Steps 5 and 6 of the checklist above: each picture at full size, and the app used by hand |
| Mac Settings: pushed pages (Recently Deleted, Printer Bed, About) put the back button centred on a row of its own; the printer list drew each row as a bordered button | 20 Nov sweep, Mac | The Mac Settings window has tabs (General, Printer, Recently Deleted, About), as Mac Settings windows do; choice rows use `.choiceRow()`; checked with the Mac sweep in light and dark |
| A smooth-scrolling mouse wheel or a Magic Mouse panned the Mac viewer instead of zooming | Build 21, Mac | `ModelCanvasView.scrollWheel`: only a scroll that starts with fingers on the trackpad (counted from its touches; a Magic Mouse sends none) pans; everything else zooms, whatever its deltas; `CanvasFramingTests.wheelAndMagicMouseZoomTrackpadPans` |
| A folder's count never updating when a file arrived inside it from outside the app (the Finder, iCloud from another device): only the open folder was watched | Build 20 review | `FolderWatcher.subfolders(of:onChange:)`; a folder that can't be listed shows "Folder", not "0 items"; `FileLibraryTests.subfolderCountsFollowFilesArrivingInside` |
| Library cards couldn't be dragged on iPhone and iPad (no moving onto a folder, no dragging a model out to Files or a slicer) | Owner, after build 20 | `.libraryCardActions(_:menu:)` on iOS cards, `.libraryDraggable(_:)` on the Mac's cards and rows, `LibraryDragItem` carrying the file and its URL; `SourceRulesTests.dragSourcesComeFromLibraryDraggable`. Open: on iOS a drag begun on a list row landed nowhere in the app, so iOS list rows don't drag yet (Move… there) |
| New text left out of the string catalogs (command-line builds never add keys), so it shows in English everywhere: the Mac Settings "General" tab | Build 26 | `scripts/check-strings.sh` |
| German "bewegen" (move physically) for moving files, which is "verschieben" | Build 26 | `scripts/check-strings.sh` |
| Mac measure points drawn mirrored top to bottom (marker layers flipped on top of AppKit's own flip), so they showed far from the click and slid as the model turned | Owner, 22 Nov (macOS) | `MacMeasureTests.markerDrawsUnderTheClick` |
| Mac clicks dropped when the pointer moved a point or two (counted as a drag, which also nudged the model) | Owner, 22 Nov (macOS) | `ModelCanvasView.clickSlop`; `MacMeasureTests.wobblyClickStillPicks` |
| Mac measuring felt dead: a click waited out the double-click interval, and a second click in that time (or before a pick finished) cancelled the first | Owner, 22 Nov (macOS) | Clicks pick at once and picks run in order; double-click fits only with no tool open; `MacMeasureTests.quickClicksEachPick` |
| Streaks in a cross-section (the Benchy's bow): solids that touch have an inward and an outward face in one place, and a cut that opens onto both drew them pixel by pixel | 24 Dec App Store picture, Mac | `SceneRenderer` sets the inward faces back a hair, so the outward ones win; `SectionTests.touchingSolidsShareACleanFace` |
| A card dragged out of its long-press menu faded almost away, then came back a different size | Owner, iPhone | `.libraryCardActions(_:menu:)` gives the drag its own picture; seen on a recording, before and after |
| A card pressed again just after it was put down lifted in a square-cornered box, name and all | Owner's recording, 31 Dec, build 31, iPad mini | `CardPicture` in `CardActions`: only the rounded picture lifts; seen on an iPad simulator recording, before and after, models and folders |
| A folder turned blue while dragged | Seen checking the row above | `LiftedCard` tints its picture; seen on the same recordings |
| Mac: a selected card's outline lost its sides and top while dragged | Owner's recording, 1 Jan, build 33 | `.libraryDraggable(_:)` takes in `Size.dragPictureRoom` round the card; `SourceRulesTests.macDragPictureTakesInTheSelection`; seen mid-drag, before and after |
| A card's drag looked different each time: a larger picture, two overlapping ones, a card that vanished from its place and came back mid-drag | Owner's recording, 1 Jan, build 33, iPad mini | One picture (`LiftedCard`) for the menu and the drag, and the card's place stays empty until the drag ends (`DragProgress`); seen on iPad simulator recordings, before and after, with and without the menu, models and folders; `SourceRulesTests` `gridCardMenusCarryTheCardsPicture` |
| A card stayed invisible after its drag, though its file was still there | Seen once checking the row above, iPhone simulator, a slow first press after a restart; cause not found | `CardAbsence`: a finished drag can't empty the card's place again, and the place fills after `Motion.dragLimit` even if the drag's end never arrives (so a drag held longer shows its card again); seen coming back on the iPhone simulator with the drag's end thrown away; `SourceRulesTests` `draggedCardsComeBack` |
| As a drag began, the card under the finger could be blank for a moment | Seen on iPhone simulator recordings, 1 Jan | iOS first carries a live copy of everything inside the card's menu, so the card's place empties outside it (`CardActions`); seen on recordings of the first drag after a restart, where it had been blank; `SourceRulesTests` `gridCardMenusCarryTheCardsPicture` |
| A card dropped on its own page shrank to nothing, as if it had gone somewhere | Owner's recording, 1 Jan, build 33, iPad mini | `.movesLocalDrops(to:root:)` calls off a drop where the file already is, by `FileLibrary.dropMoves`; seen on iPad simulator recordings, before and after, and a drop on a folder still moved the file |
| "Move to ‹parent›" stayed on screen after a card was let go, until the folder was left | Owner's recording, 1 Jan, build 34, iPad mini | A drop that's called off never clears `isTargeted`, so `.tracksLocalDrag(_:isTargeted:)` clears it from the page's drop session; `SourceRulesTests.calledOffDropsClearThePage`; seen on iPad simulator recordings, before and after: let go on the page, over the top bar, twice running, and on the chip |
| "Move to ‹parent›" didn't show on the first drag after opening the app | Owner, 1 Jan, build 34, iPad mini; not recorded, not seen here | The chip also follows the card that was picked up (`LibraryDrag.absence`), not only the page's `isTargeted`; seen on the first drag after opening, in the iPad simulator |
| A card let go on its own page took about a second to come back | Owner's recording, 1 Jan, build 34, iPad mini | The drag's end comes only after its picture has faded: the page's drop session, which hears at once, calls it off (`CardAbsence.callOff`); `SourceRulesTests.draggedCardsComeBack`; on iPad simulator recordings the card starts back as it's let go, where it had waited 0.8 s |
| A dragged model that's only in iCloud showed a cloud tile instead of its picture | Seen in the same recording | `ModelThumbnail` takes the picture from memory for these too (`ThumbnailStore.cachedShared`): a lifted card is drawn once; `SourceRulesTests.liftedCardsShowTheCardsPicture`; seen before and after in the iPad simulator with the models made to look undownloaded |
| A card picked up before its picture had drawn kept a grey cube in its menu and every later drag | Seen checking the rows above, iPad simulator | The lifted card is made again when the card's picture arrives (`ThumbnailShown`); same test; seen on recordings, before and after |
| Quick Look: a strip along the bottom of the preview in another colour | Owner's recording, 1 Jan, build 33, iPad mini | The preview sits on Quick Look's own background, with no stage of ours to end short; seen on the iPad simulator in light and dark |
| Mac Settings: the window said Settings or Printer Bed while the tab said General or Printer | Recording test, 1 Jan, build 33 | One name for each tab and its title; `SourceRulesTests` `macSettingsTabsMatchTheirTitles` |
| Mac Settings: the bar behind the tabs faded in under the pointer and flashed at each click | Owner's recording, 1 Jan, build 33 | A fixed background in the window's own colour (with none, a scrolled page showed through the tabs); `SourceRulesTests.macSettingsBarKeepsItsBackground`; seen and measured under the pointer, before and after |
| Shortcuts, Siri and the Mac's Spotlight could look a model up before the iCloud library was ready, and miss it | Found reading the code, 28 Dec | `SpotlightIndexer.url(for:)` and every Shortcuts lookup wait for `FileLibrary.shared.settle()`; `SourceRulesTests.shortcutsWaitForTheLibrary` |
| The size chip covered the top of a tall model on an upright iPhone, and with the plate button on one on its side | 31 Dec simulator check, iPhone | The room is worked out from the chips' measured height, not a share guessed per layout; `SectionTests.tallModelStaysBelowTheChips` |
| Quick Look: the model moved sideways as it took over from the thumbnail, and on a wide screen grew too | 31 Dec simulator check, iPhone and iPad | `OrbitCamera.fitTightly` frames a recentred model as in the thumbnail's square, through the same lens; `SectionTests.previewMatchesTheThumbnail` |
| An empty folder's page was white, not the grey of the others | 31 Dec simulator check, iPad mini | `FolderView` sets the background once, round every state; the same on `LocationTab`'s missing folder; `SourceRulesTests.emptyPagesHaveTheGroupedBackground` |
| Search, and Recents with nothing in it, were white too: iOS drops an empty list's grey | 1 Jan sweep, iPhone and iPad, light | `.groupedPage()` on every list that can be empty, Recently Deleted included; the rule above had trusted the list to keep its own |
| The sweep's Mac Settings picture showed the library | 1 Jan sweep | `scripts/sweep.sh` takes the window that isn't the library, and says so when there is none |
| Mac: the size chip covered the top of a tall model at the default window size, most of all with a tool open | 28 Dec check | `ModelCanvasView.topObscured(below:bottom:)`, from the chips as measured; `SectionTests.tallModelStaysBelowTheChips`; `scripts/sweep.sh mac`, and an iPad turned on its side |
| iPhone Duo: the model sat off centre, running under the bars at the side and, open (and on an iPhone on its side), under the size chip; half open, the My Models \| Browse switch lay across the fold | 24 Dec check, all three postures | `ViewerScreen.rail` and `topObscured`; `clearOfFold()` on the switch; `SectionTests.coveredEdgesMoveTheModel`; `scripts/sweep.sh duo` |
| iPhone or closed iPhone Duo on its side: a tool's panel, docked at the side, hid up to half the model | 24 Dec check | `ViewerScreen.obscuredAtSide`; the Duo keeps its panel at the bottom (`dockedPanel`) |
| A sliced file (`.gcode.3mf`) said "Nothing to Show", as if something had broken, when it holds only G-code and no model | Owner, 25 Dec (macOS) | `ModelError.sliced`, with its own message in `FriendlyError`; `ReaderTests` `slicedFileWithoutAModelSaysSo` |
| Copies of one object on different plates: each plate showed them all | 28 Dec review | `ThreeMFReader` reads `instance_id` too; `ReaderTests` `plateShowsOnlyItsOwnCopies` |
| The Finder's preview couldn't be turned: the faded thumbnail still took every drag | 28 Dec review | Hidden when the fade ends; `SourceRulesTests` `fadedViewsAreHidden` |
| A crafted 3MF stopped the app: a number past the integer range, a plate number below 1, or a huge transform (then Auto Orient) | 28 Dec review | `ByteScan.parseInt`, `ThreeMFReader.isInRange`, `AutoOrient.gridIndex`; `HostileFileTests` |
| Pulling out a disk while a model loaded could stop the app | 28 Dec review | `.mappedIfSafe`; `SourceRulesTests` `filesAreMappedOnlyWhereSafe` |
| A renamed or moved model, or one in a renamed folder, vanished from Recents | 28 Dec review | `FileLibrary.onRelocate` to `RecentsStore.follow`; `FileLibraryTests` `renamesAndMovesAreReported`, `pathsFollowTheirFolder` |
| Two quick taps on Save to Library made two copies | 28 Dec review | `FileLibrary.saving`; `FileLibraryTests` `savingTwiceAtOnceCopiesOnce` |
| A slow open showed only the library's picture, as if stuck | 28 Dec review | `ViewerScreen.loadingSign` after `Motion.slowLoadDelay`; `FACETS_SLOW=<seconds>` shows it |
| A tap waiting behind another picked with the camera as it was later | 28 Dec review | `ModelCanvasView.Sight`; `MacMeasureTests` `turningAfterAClickKeepsItsPoint` |
| Shortcuts gave a file's size as saved, not in the unit chosen in the viewer | 28 Dec review | `UnitChoices.openingSize`; `UnitChoicesTests` |
| VoiceOver's canvas actions, a new folder's name and Edit › Undo stayed in English | 28 Dec review | `CanvasWords.localized`; `SourceRulesTests` `canvasesSpeakTheUsersLanguage` |
| "File Not Found" on a model another app had just sent, over and over; the same for Spotlight results and Recents just after launch, and Recents could drop its library rows | App Store review, December (iOS 1.2.1); not reproduced on a device | iOS can keep the iCloud folder from a launch until the app asks for it, so the library could start in the wrong place: `FileLibrary.settle` and `place(for:)`; `FileLibraryTests` `aSentCopyKeepsItsAddressWhileICloudConnects` |
| "File Not Found" when the sending app deleted its file before Facets had read it | App Store review, December (iOS 1.2.1); reproduced on the simulator with the read held back | `ReceivedFile`, taken in `Router.open` before anything waits; `FileLibraryTests` `aReceivedFileOutlivesItsSender`; `SourceRulesTests` `aSentFileIsHeldBeforeAnythingWaits` |
| After one file failed to open, every file sent after it showed the same error, and one sent over an open model showed that model under its own name, until the viewer was closed | App Store review, December (iOS 1.2.1); reproduced on the simulator | `ViewerScreen` `.id(file)` in `RootView`, and `ModelFileRef.attempt` for the same file again; `SourceRulesTests` `eachFileGetsItsOwnViewer` |
