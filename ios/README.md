# Shelf (iOS)

A native iPhone and iPad app for Noel's vinyl shelf, written in SwiftUI for iOS 18 and later. The 122 records and 109 covers come from `../vinyl-shelf/index.html` and are bundled into the app, so it works offline.

The redesign follows [`DESIGN.md`](DESIGN.md), a UX review of the web version benchmarked against Apple Music, Photos, Discogs and Letterboxd.

## Run it

1. Open `VinylShelf.xcodeproj` in Xcode 16 or later.
2. Select the **VinylShelf** target, go to **Signing & Capabilities**, choose your team and change the bundle ID from `com.example.vinylshelf` to one of your own.
3. Pick your iPhone or a simulator and press ⌘R.

The project uses Xcode 16's folder-synced groups, so any file added under `VinylShelf/` is part of the build automatically.

## What's in v1

- **Library:** a cover grid. Pinch to switch between 2, 3 and 4 columns. Sort by artist, title, recently played or most played. Short category chips sit above the grid. In artist sort the grid has pinned letter headers and an A–Z scrubber. At accessibility text sizes it switches to a list.
- **Record page:** opens with a zoom transition from the cover. The background is tinted from the cover art and the vinyl slides out from behind the sleeve, rotating only while the record is spinning. Pressing details (label, catalogue number, year, format, edition, obi) are picked out of the notes. A "Check" status shows on the page, with a **Mark as Verified** button. Plays are logged with dates.
- **Spinning:** what's on the turntable now. **Done** logs a play. **Pick for Me** chooses a record, favouring ones you haven't played lately. Recently played records are listed below.
- **Collection:** totals, a chart by category, and smart shelves: Favourites, Needs Checking, With Obi, Most Played and Never Played.
- **Search:** searches artist, title and pressing notes (e.g. "obi", "TBM", "RSD"), ignoring accents. Results can be narrowed by category. Swipe a result to log a play or favourite it.
- Touch and hold any cover for Spin, Log a Play, Favourite, Edit and Share.
- Edits, favourites and plays are saved to `shelf-user.json` in Application Support. The bundled catalogue is never changed, so updating it later won't overwrite your edits.

## Data

- `VinylShelf/Resources/records.json` holds the catalogue: `id`, `artist`, `title`, `category`, `notes`, `needsCheck` and `art`.
- `VinylShelf/Resources/Art/art-NNN.jpg` holds the covers, numbered by record `id`. Records without art get a generated sleeve.

## Not yet built (P1/P2 in DESIGN.md)

Adding new records with a cover photo, Home and Lock Screen widgets, Siri and Shortcuts actions, JSON export, and a Live Activity for Now Spinning.
