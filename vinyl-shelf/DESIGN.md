# Vinyl Shelf for iPhone: UX redesign spec

> This review was written as a SwiftUI spec, and `index.html` now implements it as a web page that behaves like an iPhone app. SwiftUI names below map to web equivalents: system fonts (`ui-serif` gives New York, `ui-rounded` gives SF Pro Rounded), View Transitions for the zoom, and a long-press menu for the context menu. Left out on the web: haptics (iOS Safari has no vibration API), widgets, App Intents and Live Activities. Persistence is `localStorage` in place of SwiftData.

Design direction in one line: **the covers are the interface.** A dense, Apple Music-grade cover grid as home, a zoom transition into an immersive detail page tinted by the sleeve, and a collector layer (Now Spinning, plays, favourites, editable notes) that turns a catalogue into something you open every time you put a record on.

---

## 1. Critique of the current design (ranked by impact)

1. **One record at a time is the wrong browsing model for 122 items.** Seeing the whole shelf takes 121 swipes. There is no overview.
2. **The vinyl-disc gimmick costs about 40% of the screen.** The disc sliding out is charming once and then becomes dead space that shrinks the cover, which is the only thing worth looking at.
3. **No detail view.** Notes like "TBM-19, with Shigeharu Mukai. 180g reissue with obi" are the most valuable data, and they are shown as one grey line, or not at all.
4. **Category chips truncate and hide.** "Japanese pop, city pop & fusion" doesn't fit; the selected chip scrolls off-screen (see the Jazz screenshot). Six long labels are not chip material.
5. **Status is invisible.** Nine records are "Check" (unverified), and the UI never says which.
6. **The A–Z strip fights the carousel.** It jumps the carousel but gives no feedback beyond a highlight, dims letters inconsistently, and sits where the home indicator wants space.
7. **Nothing to do.** It is read-only and stateless: no favourites, no "what am I playing", no sort, no share.
8. **Generic web chrome.** A 40pt pill search bar, custom fonts, a flat navy/amber palette and a centered title stack all read as a website. No large titles, materials, context menus or haptics.

## 2. Benchmarks: what we borrow

| App | Pattern borrowed | Why |
|---|---|---|
| **Apple Music** (Library, Albums) | 2-column cover grid, title/artist under the cover, large title, sort menu in the toolbar, album detail with big art and a tinted background | It is the reference users already know for albums; matching it makes the app feel native on day one. |
| **Apple Photos (iOS 18)** | Pinch to change grid density (2/3/4 columns), zoom transition from a thumbnail into the full view | Lets the shelf go from "browse" to "see the whole wall" with one gesture. |
| **Sleeve / Albums** (indie, Apple Design-quality) | Cover-art-derived accent colour, restrained type, art-first detail | Each record gets its own atmosphere at no design cost per record. |
| **Letterboxd** | Favourites as a first-class shelf, simple personal stats ("logged" counts), a diary of plays | Gives a personal, read-only catalogue a reason to be opened again. |
| **Discogs** | Structured pressing metadata (label, cat#, year, format, edition) as labelled rows | The notes are already half-structured; showing them as fields reads as serious collector software. |
| **Contacts / Music Songs list** | `List` with `sectionIndexTitles`-style A–Z scrubber on the trailing edge | The native solution to issue 6. |

## 3. Information architecture

`TabView` with the iOS 18 `Tab` API, three tabs plus the system search tab:

1. **Library** (`square.grid.2x2`): the shelf. `NavigationStack`, large title "Shelf".
2. **Spinning** (`record.circle` / fallback `opticaldisc`): Now Spinning, recent plays, "Pick for me".
3. **Collection** (`chart.bar.xaxis`): stats, categories, favourites, "Needs checking".
4. **Search** (`Tab(role: .search)`): native search tab.

Navigation:
- Grid cell to **Record detail**: `NavigationLink(value:)` + `.navigationTransition(.zoom(sourceID:in:))` with `.matchedTransitionSource` on the cover. Swipe down / edge-swipe to dismiss back into the grid.
- **Edit / Add record**: `.sheet` with its own `NavigationStack`.
- Category, Favourites, Needs checking: pushed filtered Library views (the same grid view with a predicate).
- Settings (export JSON, appearance): `.sheet` from the Collection toolbar.

Data: bundled `records.json` + `Assets` covers seeded once into **SwiftData** (`Record` model: id, artist, title, sortArtist, category, notes, status, coverAssetName, isFavourite, plays: [Play], dateAdded, userEdited). Never re-seed over user edits; match on id.

## 4. Screen-by-screen

### 4.1 Library
- **Layout:** `ScrollView` + `LazyVGrid` with adaptive columns. Default 2 columns on iPhone, 16pt gutters, 20pt row spacing. Cell = square cover (`RoundedRectangle(cornerRadius: 6)` clip, 0.5pt `separator` stroke so white sleeves don't vanish), then title (`.subheadline` semibold, 1 line) and artist (`.subheadline`, `.secondary`, 1 line).
- **Status:** "Check" records show a small `exclamationmark.circle.fill` in `.orange` at the cover's top-right, on `.ultraThinMaterial` circle.
- **Pinch:** `MagnifyGesture` cycles 2 → 3 → 4 columns (4 hides text and shows cover only). `.sensoryFeedback(.selection)` on each step. Persist in `@AppStorage`.
- **Sectioning:** when sorted by artist, `LazyVGrid` with `Section` headers (`pinnedViews: [.sectionHeaders]`), header = letter in `.title3.bold()` on `.bar` material. Trailing A–Z index: a custom `SectionIndex` view (vertical `VStack` of `.caption2.bold()` letters) driving `ScrollViewReader.scrollTo`, with `.sensoryFeedback(.selection)` per letter and a magnified letter bubble while dragging. Shown only in artist sort.
- **Toolbar:** trailing `Menu` (`line.3.horizontal.decrease.circle`) containing a `Picker` for Sort (Artist, Title, Recently added, Recently played, Most played) and a `Picker` for Category (All + 6). An active filter tints the icon and shows a removable capsule under the large title: "Jazz · 31 ×".
- **Category shortcut:** a horizontally scrolling row of **short** labels above the grid: All, Jazz, Japanese Jazz, City Pop, Pop & Indie, Hip-hop & More, Christmas. Render as `Button`s with `.buttonStyle(.bordered)` / `.borderedProminent` for the selected one, `.controlSize(.small)`; `ScrollViewReader` keeps the selected one visible. Full category names are used in detail and stats.
- **Context menu** (long press on cover, with the cover as `preview`): Mark as Spinning (`play.circle`), Log a Play (`plus.circle`), Favourite/Unfavourite (`heart`), Edit (`pencil`), Share (`ShareLink`, cover image + "Artist – Title").
- **Count:** secondary caption under the large title: "122 records".

### 4.2 Record detail
- **Background:** full-bleed gradient from the cover's dominant colour (top) to `systemBackground` (about 55% down). Colour extracted once at seed time and stored (see §5).
- **Hero:** cover at screen width minus 32pt, 8pt radius, `shadow(radius: 24, y: 12)` tinted with the cover colour. Behind it, a subtle black disc peeks 12% out of the right edge; on appear it slides out with `.spring(duration: 0.6, bounce: 0.25)` and, only while Spinning, rotates slowly (33⅓ rpm = 1.8s/rev, `TimelineView(.animation)`). This keeps the original's charm where it has room.
- **Header block:** title `.title.bold()` (`.fontDesign(.serif)`, New York), artist as a `Button` in the accent colour that pushes a Library filtered to that artist, category as a secondary caption.
- **Primary actions:** `.borderedProminent` **Spin This** (`play.fill`, cover-accent tint) plus a favourite toggle (`heart.fill`, `.symbolEffect(.bounce)`, `.sensoryFeedback(.success)`).
- **Pressing section:** grouped inset card (`.background(.regularMaterial, in: .rect(cornerRadius: 12))`) with `LabeledContent` rows parsed from notes where possible: Label (Three Blind Mice, King / Paddle Wheel, Pony Canyon), Catalogue no. (TBM-19, NAS-2090), Year, Format (2LP, 12" single, 45 RPM, Box set), Edition (180g reissue, RSD 2026, Clear orange), Extras (Obi). Unparsed remainder shows as a free-text "Notes" row.
- **Status row:** Confirmed shows `checkmark.seal.fill` green; Check shows `exclamationmark.circle.fill` orange with a "Mark as verified" button.
- **Plays section:** "Played 7 times · last 3 Dec" plus the last 5 dates; "Log a play" button.
- **Toolbar:** `ShareLink` and an Edit button (opens sheet).

### 4.3 Search
- Native search tab, `.searchable` with `.searchSuggestions`. Matches artist, title, notes (so "obi", "TBM", "RSD" work) using diacritic- and case-insensitive matching (Bjork finds Björk).
- **Empty query:** "Recent searches" plus suggestion tokens: `.searchScopes` for category, plus tokens: With obi, Needs checking, Favourites.
- **Results:** `List` rows: 56pt cover thumbnail, title, artist, and the matched note fragment highlighted (`AttributedString` with bold run). Swipe actions: leading Log Play (green), trailing Favourite (pink).
- **No results:** `ContentUnavailableView.search(text:)`.

### 4.4 Spinning (earns its place: it is the daily-use screen)
- **Now Spinning card:** large cover with rotating disc, title, artist, "Started 12 min ago", and a `Button("Done")` that ends the session and logs the play.
- **Empty state:** `ContentUnavailableView("Nothing on the turntable", systemImage: "opticaldisc", description: ...)` with a **Pick for Me** button.
- **Pick for Me:** shuffles covers in a brief 0.8s card riffle (`.contentTransition` + `.sensoryFeedback(.impact(weight: .light))` per tick, a final `.success`), weighted towards records not played in 30+ days.
- **Recently played:** horizontal row of 120pt covers with relative dates.

### 4.5 Collection
- **Hero stats:** three big numerals in `.largeTitle.rounded` with captions: Records (122), Artists, Plays this month.
- **By category:** Swift Charts horizontal `BarMark`, bars tinted per category; tapping a bar pushes the filtered Library.
- **Shelves:** `List` rows (`.insetGrouped`) for Favourites, Needs Checking (9), Most Played, Never Played, Recently Added, each with count and a fanned 3-cover thumbnail.
- **Empty states:** Favourites empty: `ContentUnavailableView("No favourites yet", systemImage: "heart", description: "Long-press any cover to add it.")`.

### 4.6 Edit / Add record (sheet)
`Form`: artist, title (`TextField`), category (`Picker`), status (`Toggle` "Details verified"), notes (`TextField(axis: .vertical)`), cover (`PhotosPicker` + "Scan cover" using camera via `PhotosPicker`/`UIImagePickerController`). Cancel/Save in toolbar; `.interactiveDismissDisabled` when dirty.

### 4.7 Missing art (12 records)
Generated sleeve: category colour, artist + title in New York bold, faint label-ring watermark. Rendered once via `ImageRenderer` and cached.

## 5. Visual system

- **Colour:** system backgrounds (`systemBackground`, `secondarySystemGroupedBackground`) everywhere; content brings the colour. App accent = **amber** `#E89A2C` (light) / `#F4B04A` (dark), a nod to the original. Per record, an **art colour** pair (dominant + contrasting accent) extracted at seed via `CIAreaAverage` on a downscaled image plus a saturation/contrast guard (fallback to app accent if contrast vs. white/black text < 4.5:1). Used only on the detail page and Spinning card. Category colours (charts, placeholders): Jazz indigo, Japanese jazz teal, City pop pink, Pop/indie orange, Hip-hop/other purple, Christmas red, all system colours so they adapt to dark mode. Drop the navy paper background.
- **Typography:** SF Pro for UI. **New York** (`.fontDesign(.serif)`) for record titles in detail, Spinning and placeholders, giving a liner-notes feel. **SF Pro Rounded** for stats numerals only. Styles: large title (nav), `.title` bold (detail title), `.title3` (section letters), `.headline`/`.subheadline` (cells), `.footnote` (labels), `.caption2` (index). No fixed sizes; all Dynamic Type.
- **Spacing:** 4pt base; 16pt margins; 24pt between detail sections.
- **Radii:** covers 6pt (grid) / 8pt (hero); cards 12pt; all `.continuous`.
- **Materials:** `.bar` for pinned headers, `.regularMaterial` for detail cards over the tint, `.ultraThinMaterial` for badges on covers. Tab bar and nav bar stay system.
- **SF Symbols:** `square.grid.2x2`, `opticaldisc`, `chart.bar.xaxis`, `magnifyingglass`, `heart`/`heart.fill`, `play.fill`, `plus.circle`, `checkmark.seal.fill`, `exclamationmark.circle.fill`, `line.3.horizontal.decrease.circle`, `square.and.arrow.up`, `pencil`, `shuffle`.
- **App icon:** a single record seen at a slight angle, black vinyl with an amber label, half out of a deep navy sleeve, on a navy-to-midnight gradient. Provide light, dark and tinted (iOS 18) variants; tinted uses the disc silhouette only.

## 6. Features, prioritised

**P0 (v1)**
- Cover grid with pinch density, sort, category filter, A–Z index.
- Zoom transition to detail; pressing details as labelled rows; status surfaced.
- Search across artist/title/notes with scopes.
- Favourites; Now Spinning; Log a play with history; Pick for Me.
- Edit notes/status/category (SwiftData; bundled data never overwrites edits).
- Share a record (image + text).
- Generated placeholders; art-derived colour.

**P1**
- Add a record (manual entry + photo of cover).
- Collection tab stats and smart shelves (Never played, Most played).
- Home Screen widget: Now Spinning / Random Pick (small, medium). Lock Screen accessory widget with the current cover.
- App Intents: "Pick a record", "What's spinning", "Log a play" for Siri, Shortcuts and the Action button; `Spotlight` indexing via `IndexedEntity`.
- Export/import JSON via `fileExporter` (local backup).

**P2**
- Live Activity for Now Spinning with an elapsed side timer.
- Wishlist shelf; "Open in Apple Music" deep link using `MusicKit` catalogue search.

## 7. Accessibility and platform polish

- **Dynamic Type:** grid cells keep two lines; at accessibility sizes switch the Library to a 1-column `List` layout automatically (`@Environment(\.dynamicTypeSize).isAccessibilitySize`). Detail rows use `LabeledContent`, which stacks vertically at large sizes.
- **VoiceOver:** each grid cell is one element, `.accessibilityElement(children: .combine)`, label "The Low End Theory, by A Tribe Called Quest, Hip-hop. Needs checking." Add `.accessibilityActions` for Spin, Favourite, Log play (mirrors the context menu). Covers are decorative (`.accessibilityHidden`) in cells. Section index is `.accessibilityAdjustableAction` to step letters.
- **Reduce Motion:** no disc rotation or slide; zoom transition falls back to the system crossfade; Pick for Me shows the result directly.
- **Contrast/colour:** art-tinted text always passes 4.5:1 or falls back; status never by colour alone (symbol + label).
- **Dark mode:** system-driven; cover strokes switch to `white.opacity(0.12)`.
- **iPad and landscape:** `NavigationSplitView` on iPad with sidebar (Library, Spinning, Collection, categories, shelves) and adaptive grid (`GridItem(.adaptive(minimum: 160))`). On iPhone landscape the grid goes to 4–5 columns; detail uses a two-column layout (cover left, info right).
- **Performance:** 300px grid thumbnails cached at seed; full art only in detail.
