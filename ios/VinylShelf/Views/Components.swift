import SwiftUI

// MARK: - Cover

/// A record's cover, or a generated sleeve when there's no art.
struct CoverView: View {
    let record: Record
    var cornerRadius: CGFloat = 6
    var full = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let img = full ? Art.image(record.art) : Art.thumbnail(record.art) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                PlaceholderSleeve(record: record)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 0.5)
        }
    }
}

/// Generated sleeve for the records without art: category colour, title in New York, a faint label ring.
struct PlaceholderSleeve: View {
    let record: Record

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            let tint = record.categoryStyle.color
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [tint, tint.mix(with: .black, by: 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .strokeBorder(.white.opacity(0.14), lineWidth: s * 0.06)
                    .frame(width: s * 0.9, height: s * 0.9)
                    .offset(x: s * 0.35, y: -s * 0.45)
                VStack(alignment: .leading, spacing: s * 0.02) {
                    Text(record.title)
                        .font(.system(size: max(s * 0.1, 9), weight: .bold, design: .serif))
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                    Text(record.artist)
                        .font(.system(size: max(s * 0.06, 7), weight: .medium))
                        .opacity(0.8)
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(s * 0.08)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Disc

/// The vinyl, drawn: grooves, a sheen and a coloured centre label. Rotates at 33⅓ rpm while `spinning`.
struct DiscView: View {
    var label: Color
    var spinning: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !spinning || reduceMotion)) { ctx in
            let angle = spinning && !reduceMotion
                ? Angle.degrees(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8 * 360)
                : .zero
            disc.rotationEffect(angle)
        }
        .accessibilityHidden(true)
    }

    private var disc: some View {
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                Circle().fill(Color(white: 0.06))
                ForEach(0..<14) { i in
                    Circle()
                        .stroke(Color.white.opacity(i.isMultiple(of: 4) ? 0.07 : 0.035), lineWidth: 0.6)
                        .padding(s * (0.04 + CGFloat(i) * 0.022))
                }
                Circle().fill(AngularGradient(colors: [.white.opacity(0.14), .clear, .clear, .white.opacity(0.1), .clear, .clear, .white.opacity(0.14)], center: .center))
                Circle().fill(label).frame(width: s * 0.34, height: s * 0.34)
                    .overlay(Circle().fill(.white.opacity(0.25)).frame(width: s * 0.08).offset(x: s * 0.07))
                Circle().fill(Color(white: 0.85)).frame(width: s * 0.03, height: s * 0.03)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .shadow(color: .black.opacity(0.35), radius: 12, y: 8)
    }
}

// MARK: - Grid cell

struct RecordCell: View {
    let record: Record
    var showText = true

    @Environment(ShelfStore.self) private var store
    @Environment(\.zoomNamespace) private var ns

    var body: some View {
        NavigationLink(value: Route.record(record.id)) {
            VStack(alignment: .leading, spacing: 6) {
                CoverView(record: record)
                    .overlay(alignment: .topTrailing) { badges }
                    .zoomSource(id: record.id, in: ns)
                if showText {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(record.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text(record.artist).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .recordActions(record)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var badges: some View {
        HStack(spacing: 4) {
            if store.spinning?.id == record.id {
                badge("play.circle.fill", .accentColor)
            }
            if store.isFavourite(record.id) { badge("heart.fill", .pink) }
            if record.needsCheck { badge("exclamationmark.circle.fill", .orange) }
        }
        .padding(5)
    }

    private func badge(_ symbol: String, _ tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.caption2.weight(.bold))
            .foregroundStyle(tint)
            .padding(4)
            .background(.ultraThinMaterial, in: .circle)
    }

    private var accessibilityText: String {
        var parts = ["\(record.title), by \(record.artist)", record.categoryStyle.short]
        if store.spinning?.id == record.id { parts.append("Now spinning") }
        if store.isFavourite(record.id) { parts.append("Favourite") }
        if record.needsCheck { parts.append("Needs checking") }
        return parts.joined(separator: ". ")
    }
}

/// Compact list row, used in search results and at accessibility text sizes.
struct RecordRow: View {
    let record: Record
    var highlight: String = ""

    var body: some View {
        HStack(spacing: 12) {
            CoverView(record: record, cornerRadius: 4)
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.title).font(.body.weight(.semibold)).lineLimit(2)
                Text(record.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if !record.notes.isEmpty, !highlight.isEmpty,
                   record.notes.range(of: highlight, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                    Text(highlighted(record.notes, highlight)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if record.needsCheck {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                    .accessibilityLabel("Needs checking")
            }
        }
    }

    private func highlighted(_ text: String, _ term: String) -> AttributedString {
        var a = AttributedString(text)
        for word in term.split(separator: " ") {
            if let r = a.range(of: String(word), options: [.caseInsensitive, .diacriticInsensitive]) {
                a[r].font = .footnote.bold()
                a[r].foregroundColor = .primary
            }
        }
        return a
    }
}

// MARK: - Actions on a record (context menu + VoiceOver)

struct RecordActions: ViewModifier {
    let record: Record
    @Environment(ShelfStore.self) private var store
    @State private var editing = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                let spinning = store.spinning?.id == record.id
                Button(spinning ? "Take Off Turntable" : "Spin This", systemImage: spinning ? "stop.circle" : "play.circle") {
                    spinning ? store.stopSpinning() : store.spin(record.id)
                }
                Button("Log a Play", systemImage: "plus.circle") { store.logPlay(record.id) }
                Button(store.isFavourite(record.id) ? "Unfavourite" : "Favourite",
                       systemImage: store.isFavourite(record.id) ? "heart.slash" : "heart") {
                    store.toggleFavourite(record.id)
                }
                Divider()
                Button("Edit", systemImage: "pencil") { editing = true }
                RecordShareLink(record: record)
            } preview: {
                CoverView(record: record, cornerRadius: 8, full: true).frame(width: 300, height: 300)
            }
            .accessibilityAction(named: "Spin this") { store.spin(record.id) }
            .accessibilityAction(named: store.isFavourite(record.id) ? "Unfavourite" : "Favourite") { store.toggleFavourite(record.id) }
            .accessibilityAction(named: "Log a play") { store.logPlay(record.id) }
            .sheet(isPresented: $editing) { EditRecordView(record: record) }
    }
}

extension View {
    func recordActions(_ record: Record) -> some View { modifier(RecordActions(record: record)) }
}

struct RecordShareLink: View {
    let record: Record
    var label = "Share"

    var body: some View {
        let text = "\(record.artist) – \(record.title)"
        if let img = Art.image(record.art) {
            ShareLink(item: Image(uiImage: img), message: Text(text),
                      preview: SharePreview(text, image: Image(uiImage: img))) {
                Label(label, systemImage: "square.and.arrow.up")
            }
        } else {
            ShareLink(item: text) { Label(label, systemImage: "square.and.arrow.up") }
        }
    }
}

// MARK: - Navigation

private struct ZoomNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var zoomNamespace: Namespace.ID? {
        get { self[ZoomNamespaceKey.self] }
        set { self[ZoomNamespaceKey.self] = newValue }
    }
}

extension View {
    @ViewBuilder func zoomSource(id: Int, in ns: Namespace.ID?) -> some View {
        if let ns { matchedTransitionSource(id: id, in: ns) } else { self }
    }

    /// Every tab's NavigationStack shares these destinations; record pages zoom out of their cover.
    func shelfDestinations(_ ns: Namespace.ID) -> some View {
        environment(\.zoomNamespace, ns)
            .navigationDestination(for: Route.self) { route in
                Group {
                    switch route {
                    case .record(let id):
                        RecordDetailView(id: id).navigationTransition(.zoom(sourceID: id, in: ns))
                    case .artist(let name):
                        FilteredShelfView(title: name) { $0.artist == name }
                    case .category(let name):
                        FilteredShelfView(title: CategoryStyle(name).short) { $0.category == name }
                    case .shelf(let shelf):
                        ShelfListView(shelf: shelf)
                    }
                }
                .environment(\.zoomNamespace, ns)
            }
    }
}
