import Foundation

/// Pulls Discogs-style fields out of the free-text notes ("TBM-19, 1973, with obi").
/// Anything it can't place still shows, because the detail page keeps the original note too.
struct Pressing {
    var label: String?
    var catalogue: String?
    var year: String?
    var format: [String] = []
    var edition: [String] = []
    var obi = false

    var isEmpty: Bool { label == nil && catalogue == nil && year == nil && format.isEmpty && edition.isEmpty && !obi }

    private static let labels: [(String, String)] = [
        ("King / Paddle Wheel", "King / Paddle Wheel"), ("Pony Canyon", "Pony Canyon"),
        ("Columbia Legacy", "Columbia Legacy"), ("Flying Disk", "Flying Disk"), ("Moon Records", "Moon Records"),
        ("Great Tracks", "Great Tracks"), ("Diamond West", "Diamond West"), ("Brownswood", "Brownswood"),
        ("Partisan", "Partisan"), ("Daptone", "Daptone"), ("Roulette", "Roulette"), ("Impulse!", "Impulse!"),
        ("Victor", "Victor"), ("Vetra", "Vetra"), ("Alfa", "Alfa"), ("A&M", "A&M"), ("JYP", "JYP"),
    ]

    init(notes: String) {
        let n = notes
        func has(_ s: String) -> Bool { n.range(of: s, options: .caseInsensitive) != nil }
        func first(_ pattern: String) -> String? {
            guard let r = n.range(of: pattern, options: .regularExpression) else { return nil }
            return String(n[r])
        }

        label = Self.labels.first { has($0.0) }?.1
        catalogue = first(#"\b[A-Z]{2,5}-?\d{2,5}\b"#)
        if label == nil, catalogue?.hasPrefix("TBM") == true { label = "Three Blind Mice" }
        year = first(#"\b(19[5-9]\d|20[0-3]\d)\b"#)

        if has("box set") { format.append("Box set") }
        if has("2LP") { format.append("2LP") }
        if has("12-inch") { format.append("12\" single") }
        if has("7-inch") { format.append("7\" single") }
        if has("45 RPM") { format.append("45 RPM") }
        if has("EP"), n.range(of: #"\bEP\b"#, options: .regularExpression) != nil { format.append("EP") }
        if has("180g") { format.append("180 g") }

        if has("Record Store Day") { edition.append("Record Store Day") }
        if has("original pressing") { edition.append("Original pressing") }
        if has("reissue") { edition.append("Reissue") }
        if has("Japan edition") { edition.append("Japan edition") }
        if has("anniversary") { edition.append("Anniversary edition") }
        if has("deluxe") { edition.append("Deluxe") }
        if has("collector") { edition.append("Collector's edition") }
        // Coloured vinyl: the phrase that mentions it, e.g. "Clear orange reissue" or "Big Apple Red vinyl".
        let phrases = n.components(separatedBy: CharacterSet(charactersIn: ",.")).map { $0.trimmingCharacters(in: .whitespaces) }
        let colours = ["clear", "translucent", "silver", "cobalt", "neon", "red vinyl", "blue vinyl", "white"]
        if let p = phrases.first(where: { ph in colours.contains { ph.range(of: $0, options: .caseInsensitive) != nil } }) {
            let cleaned = p.replacingOccurrences(of: #"(?i)\s*with obi"#, with: "", options: .regularExpression)
            edition.append(cleaned.prefix(1).uppercased() + cleaned.dropFirst())
        }
        obi = has("obi")
    }
}
