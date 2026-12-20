import SwiftUI
import Observation

/// Edits the user made to a bundled record. Nil fields keep the bundled value.
struct RecordEdit: Codable, Equatable {
    var artist: String?
    var title: String?
    var category: String?
    var notes: String?
    var needsCheck: Bool?
}

struct Spin: Codable, Equatable {
    var recordID: Int
    var started: Date
}

/// Everything the user owns. Saved as JSON in Application Support; the bundled catalogue is never written.
struct UserData: Codable {
    var favourites: Set<Int> = []
    var plays: [Int: [Date]] = [:]
    var edits: [Int: RecordEdit] = [:]
    var spinning: Spin?
}

@MainActor @Observable
final class ShelfStore {
    private(set) var base: [Record] = []
    private(set) var user = UserData()
    private(set) var records: [Record] = []
    private var byID: [Int: Record] = [:]

    private let saveURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("shelf-user.json")
    }()

    init() {
        if let url = Bundle.main.url(forResource: "records", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([Record].self, from: data) {
            base = decoded
        }
        if let data = try? Data(contentsOf: saveURL),
           let decoded = try? JSONDecoder().decode(UserData.self, from: data) {
            user = decoded
        }
        rebuild()
    }

    private func rebuild() {
        records = base.map { r in
            guard let e = user.edits[r.id] else { return r }
            var m = r
            if let v = e.artist { m.artist = v }
            if let v = e.title { m.title = v }
            if let v = e.category { m.category = v }
            if let v = e.notes { m.notes = v }
            if let v = e.needsCheck { m.needsCheck = v }
            return m
        }
        byID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(user)
            try data.write(to: saveURL, options: .atomic)
        } catch {
            print("ShelfStore save failed: \(error)")
        }
    }

    // MARK: Lookup

    func record(_ id: Int) -> Record? { byID[id] }

    var categories: [String] {
        let present = Set(records.map(\.category))
        return CategoryStyle.order.filter(present.contains) + present.subtracting(CategoryStyle.order).sorted()
    }

    var artistCount: Int { Set(records.map { $0.artist.lowercased() }).count }

    func isFavourite(_ id: Int) -> Bool { user.favourites.contains(id) }
    func plays(_ id: Int) -> [Date] { (user.plays[id] ?? []).sorted(by: >) }
    func playCount(_ id: Int) -> Int { user.plays[id]?.count ?? 0 }
    func lastPlayed(_ id: Int) -> Date? { user.plays[id]?.max() }

    var totalPlays: Int { user.plays.values.reduce(0) { $0 + $1.count } }

    var playsThisMonth: Int {
        let cal = Calendar.current
        return user.plays.values.joined().filter { cal.isDate($0, equalTo: .now, toGranularity: .month) }.count
    }

    /// Most recent plays across the shelf, newest first, one entry per record.
    var recentlyPlayed: [(record: Record, date: Date)] {
        user.plays.compactMap { id, dates -> (record: Record, date: Date)? in
            guard let r = byID[id], let d = dates.max() else { return nil }
            return (record: r, date: d)
        }
        .sorted { $0.date > $1.date }
    }

    func sorted(_ list: [Record], by order: SortOrder) -> [Record] {
        switch order {
        case .artist:
            list.sorted { ($0.sortArtist, $0.sortTitle) < ($1.sortArtist, $1.sortTitle) }
        case .title:
            list.sorted { $0.sortTitle < $1.sortTitle }
        case .recentlyPlayed:
            list.sorted { (lastPlayed($0.id) ?? Date.distantPast, $1.sortArtist) > (lastPlayed($1.id) ?? Date.distantPast, $0.sortArtist) }
        case .mostPlayed:
            list.sorted { (playCount($0.id), $1.sortArtist) > (playCount($1.id), $0.sortArtist) }
        }
    }

    func records(in shelf: Shelf) -> [Record] {
        switch shelf {
        case .favourites: sorted(records.filter { isFavourite($0.id) }, by: .artist)
        case .needsCheck: sorted(records.filter(\.needsCheck), by: .artist)
        case .withObi: sorted(records.filter(\.hasObi), by: .artist)
        case .mostPlayed: sorted(records.filter { playCount($0.id) > 0 }, by: .mostPlayed)
        case .neverPlayed: sorted(records.filter { playCount($0.id) == 0 }, by: .artist)
        }
    }

    // MARK: Actions

    func toggleFavourite(_ id: Int) {
        if user.favourites.contains(id) { user.favourites.remove(id) } else { user.favourites.insert(id) }
        save()
    }

    func logPlay(_ id: Int, at date: Date = .now) {
        user.plays[id, default: []].append(date)
        save()
    }

    func removePlay(_ id: Int, at date: Date) {
        user.plays[id]?.removeAll { $0 == date }
        if user.plays[id]?.isEmpty == true { user.plays[id] = nil }
        save()
    }

    var spinning: Record? { user.spinning.flatMap { byID[$0.recordID] } }
    var spinStarted: Date? { user.spinning?.started }

    /// Puts a record on the turntable. A record already spinning is logged as played first.
    func spin(_ id: Int) {
        if let current = user.spinning, current.recordID != id {
            user.plays[current.recordID, default: []].append(current.started)
        }
        if user.spinning?.recordID != id { user.spinning = Spin(recordID: id, started: .now) }
        save()
    }

    /// Takes the record off. Logs a play unless `log` is false.
    func stopSpinning(log: Bool = true) {
        guard let s = user.spinning else { return }
        if log { user.plays[s.recordID, default: []].append(s.started) }
        user.spinning = nil
        save()
    }

    /// Random pick, weighted towards records that haven't been played in a while.
    func pick(excluding: Int? = nil) -> Record? {
        let monthAgo = Date.now.addingTimeInterval(-30 * 86_400)
        let pool = records.filter { $0.id != excluding && $0.id != user.spinning?.recordID }
        let weights = pool.map { r -> Double in
            guard let last = lastPlayed(r.id) else { return 6 }
            return last < monthAgo ? 4 : 1
        }
        var roll = Double.random(in: 0..<max(weights.reduce(0, +), 0.0001))
        for (r, w) in zip(pool, weights) {
            roll -= w
            if roll < 0 { return r }
        }
        return pool.last
    }

    func update(_ id: Int, artist: String, title: String, category: String, notes: String, needsCheck: Bool) {
        guard let b = base.first(where: { $0.id == id }) else { return }
        var e = RecordEdit()
        if artist != b.artist { e.artist = artist }
        if title != b.title { e.title = title }
        if category != b.category { e.category = category }
        if notes != b.notes { e.notes = notes }
        if needsCheck != b.needsCheck { e.needsCheck = needsCheck }
        user.edits[id] = e == RecordEdit() ? nil : e
        rebuild()
        save()
    }

    func markVerified(_ id: Int) {
        guard let r = byID[id] else { return }
        update(id, artist: r.artist, title: r.title, category: r.category, notes: r.notes, needsCheck: false)
    }
}
