import SwiftUI

/// One record on the shelf. The bundled `records.json` provides these; user edits are layered on top by `ShelfStore`.
struct Record: Identifiable, Hashable, Codable {
    let id: Int
    var artist: String
    var title: String
    var category: String
    var notes: String
    var needsCheck: Bool
    var art: String?

    /// Artist without a leading "The", folded for sorting ("The Yussef Dayes Experience" sorts under Y).
    var sortArtist: String {
        let a = artist.replacingOccurrences(of: #"^(?i)the\s+"#, with: "", options: .regularExpression)
        return a.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    var sortTitle: String {
        title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    /// Section letter for the A–Z index: A–Z, or "#" for anything else.
    var letter: String {
        guard let c = sortArtist.uppercased().first, ("A"..."Z").contains(String(c)) else { return "#" }
        return String(c)
    }

    var categoryStyle: CategoryStyle { CategoryStyle(category) }

    var hasObi: Bool { notes.range(of: "obi", options: .caseInsensitive) != nil }

    /// Text used by search: artist, title and notes, case- and diacritic-insensitive.
    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        let hay = "\(artist) \(title) \(notes)"
        return q.split(separator: " ").allSatisfy {
            hay.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

/// Short labels, colours and symbols for the collection's categories. Full names stay in the data.
struct CategoryStyle: Hashable {
    let name: String
    init(_ name: String) { self.name = name }

    static let order = [
        "Jazz", "Japanese jazz", "Japanese pop, city pop & fusion",
        "Pop, R&B & indie", "Hip-hop, electronic & other", "Christmas",
    ]

    var short: String {
        switch name {
        case "Jazz": "Jazz"
        case "Japanese jazz": "Japanese Jazz"
        case "Japanese pop, city pop & fusion": "City Pop"
        case "Pop, R&B & indie": "Pop & Indie"
        case "Hip-hop, electronic & other": "Hip-hop & More"
        case "Christmas": "Christmas"
        default: name
        }
    }

    var color: Color {
        switch name {
        case "Jazz": .indigo
        case "Japanese jazz": .teal
        case "Japanese pop, city pop & fusion": .pink
        case "Pop, R&B & indie": .orange
        case "Hip-hop, electronic & other": .purple
        case "Christmas": .red
        default: .gray
        }
    }
}

enum SortOrder: String, CaseIterable, Identifiable {
    case artist, title, recentlyPlayed, mostPlayed
    var id: Self { self }
    var label: String {
        switch self {
        case .artist: "Artist"
        case .title: "Title"
        case .recentlyPlayed: "Recently Played"
        case .mostPlayed: "Most Played"
        }
    }
}

/// Smart shelves shown in the Collection tab.
enum Shelf: String, CaseIterable, Identifiable, Hashable {
    case favourites, needsCheck, withObi, mostPlayed, neverPlayed
    var id: Self { self }
    var title: String {
        switch self {
        case .favourites: "Favourites"
        case .needsCheck: "Needs Checking"
        case .withObi: "With Obi"
        case .mostPlayed: "Most Played"
        case .neverPlayed: "Never Played"
        }
    }
    var symbol: String {
        switch self {
        case .favourites: "heart.fill"
        case .needsCheck: "exclamationmark.circle.fill"
        case .withObi: "tag.fill"
        case .mostPlayed: "flame.fill"
        case .neverPlayed: "moon.zzz.fill"
        }
    }
    var tint: Color {
        switch self {
        case .favourites: .pink
        case .needsCheck: .orange
        case .withObi: .red
        case .mostPlayed: .accentColor
        case .neverPlayed: .indigo
        }
    }
}

/// Navigation destinations shared by every tab's stack.
enum Route: Hashable {
    case record(Int)
    case artist(String)
    case category(String)
    case shelf(Shelf)
}
