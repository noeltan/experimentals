import SwiftUI

struct LibraryView: View {
    @Environment(ShelfStore.self) private var store
    @AppStorage("sortOrder") private var sort: SortOrder = .artist
    @State private var category: String?
    @State private var path = NavigationPath()
    @Namespace private var ns

    private var shown: [Record] {
        store.sorted(store.records.filter { category == nil || $0.category == category }, by: sort)
    }

    var body: some View {
        NavigationStack(path: $path) {
            RecordGrid(records: shown, sectioned: sort == .artist) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        .padding(.horizontal)
                    CategoryBar(selection: $category)
                }
            }
            .navigationTitle("Shelf")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort By", selection: $sort) {
                            ForEach(SortOrder.allCases) { Text($0.label).tag($0) }
                        }
                        Picker("Category", selection: $category) {
                            Text("All Records").tag(String?.none)
                            ForEach(store.categories, id: \.self) { Text(CategoryStyle($0).short).tag(Optional($0)) }
                        }
                    } label: {
                        Image(systemName: category == nil && sort == .artist
                              ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    }
                    .accessibilityLabel("Sort and filter")
                }
            }
            .shelfDestinations(ns)
        }
        .animation(.snappy, value: category)
        .animation(.snappy, value: sort)
    }

    private var subtitle: String {
        let n = shown.count
        let noun = n == 1 ? "record" : "records"
        if let category { return "\(n) \(noun) in \(CategoryStyle(category).short)" }
        return "\(n) \(noun)"
    }
}

/// Short category labels in a horizontal row; the selected one is kept in view.
struct CategoryBar: View {
    @Binding var selection: String?
    @Environment(ShelfStore.self) private var store

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip(nil, "All")
                    ForEach(store.categories, id: \.self) { chip($0, CategoryStyle($0).short) }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection) { _, new in
                withAnimation { proxy.scrollTo(new ?? "__all", anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    @ViewBuilder private func chip(_ value: String?, _ label: String) -> some View {
        let on = selection == value
        Group {
            if on {
                Button(label) { selection = value }.buttonStyle(.borderedProminent)
            } else {
                Button(label) { selection = value }.buttonStyle(.bordered).tint(.secondary)
            }
        }
        .font(.subheadline.weight(.medium))
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .id(value ?? "__all")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The cover grid. Pinch to change density (2, 3 or 4 across; 4 hides text). Sectioned by artist letter with an A–Z index.
/// At accessibility text sizes it becomes a single-column list.
struct RecordGrid<Header: View>: View {
    let records: [Record]
    var sectioned = false
    @ViewBuilder var header: () -> Header

    @AppStorage("gridColumns") private var columns = 2
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var pinch: CGFloat = 1

    private var sections: [(letter: String, records: [Record])] {
        guard sectioned else { return [("", records)] }
        var order: [String] = []
        var groups: [String: [Record]] = [:]
        for r in records {
            if groups[r.letter] == nil { order.append(r.letter) }
            groups[r.letter, default: []].append(r)
        }
        return order.map { ($0, groups[$0]!) }
    }

    private var gridItems: [GridItem] {
        if hSize == .regular {
            let minWidth: CGFloat = columns == 2 ? 200 : columns == 3 ? 150 : 110
            return [GridItem(.adaptive(minimum: minWidth), spacing: 16, alignment: .top)]
        }
        return Array(repeating: GridItem(.flexible(), spacing: columns >= 4 ? 8 : 16, alignment: .top), count: columns)
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            List {
                header().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                ForEach(sections, id: \.letter) { section in
                    Section(section.letter) {
                        ForEach(section.records) { r in
                            NavigationLink(value: Route.record(r.id)) { RecordRow(record: r) }
                                .recordActions(r)
                        }
                    }
                }
            }
            .listStyle(.plain)
        } else {
            grid
        }
    }

    private var grid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                header().padding(.bottom, 4)
                if records.isEmpty {
                    ContentUnavailableView("No Records", systemImage: "opticaldisc",
                                           description: Text("Nothing on this shelf yet."))
                        .padding(.top, 60)
                }
                LazyVGrid(columns: gridItems, spacing: columns >= 4 ? 10 : 20, pinnedViews: sectioned ? [.sectionHeaders] : []) {
                    ForEach(sections, id: \.letter) { section in
                        Section {
                            ForEach(section.records) { r in
                                RecordCell(record: r, showText: columns < 4)
                            }
                        } header: {
                            if sectioned {
                                Text(section.letter)
                                    .font(.title3.bold())
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 6)
                                    .padding(.horizontal)
                                    .background(.bar)
                                    .padding(.horizontal, -16)
                                    .id(section.letter)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.trailing, sectioned ? 12 : 0)
                .padding(.bottom, 24)
                .scaleEffect(pinch, anchor: .top)
            }
            .overlay(alignment: .trailing) {
                if sectioned, sections.count > 3 {
                    SectionIndex(letters: sections.map(\.letter)) { letter in
                        proxy.scrollTo(letter, anchor: .top)
                    }
                }
            }
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { v in pinch = min(max(v.magnification, 0.85), 1.15) }
                    .onEnded { v in
                        withAnimation(.spring(duration: 0.35)) {
                            if v.magnification > 1.12 { columns = max(2, columns - 1) }
                            else if v.magnification < 0.88 { columns = min(4, columns + 1) }
                            pinch = 1
                        }
                    }
            )
            .sensoryFeedback(.selection, trigger: columns)
        }
    }
}

/// Contacts-style A–Z scrubber on the trailing edge.
struct SectionIndex: View {
    let letters: [String]
    let jump: (String) -> Void

    @State private var current: String?

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ForEach(letters, id: \.self) { l in
                    Text(l)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity, maxHeight: 16)
                }
            }
            .frame(width: 20)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let rowH = min(16, geo.size.height / CGFloat(letters.count))
                        let top = (geo.size.height - rowH * CGFloat(letters.count)) / 2
                        let i = Int((v.location.y - top) / rowH)
                        let l = letters[min(max(i, 0), letters.count - 1)]
                        if l != current { current = l; jump(l) }
                    }
                    .onEnded { _ in current = nil }
            )
            .overlay(alignment: .leading) {
                if let current {
                    Text(current)
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(Color.accentColor, in: .rect(cornerRadius: 16, style: .continuous))
                        .offset(x: -80)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.15), value: current)
        }
        .frame(width: 20)
        .padding(.vertical, 40)
        .padding(.trailing, 2)
        .sensoryFeedback(.selection, trigger: current)
        .accessibilityElement()
        .accessibilityLabel("Section index")
        .accessibilityValue(current ?? letters.first ?? "")
        .accessibilityAdjustableAction { dir in
            let i = letters.firstIndex(of: current ?? letters[0]) ?? 0
            let next = dir == .increment ? min(i + 1, letters.count - 1) : max(i - 1, 0)
            current = letters[next]
            jump(letters[next])
        }
    }
}

/// A grid of a subset (one artist, one category).
struct FilteredShelfView: View {
    let title: String
    let filter: (Record) -> Bool
    @Environment(ShelfStore.self) private var store

    init(title: String, filter: @escaping (Record) -> Bool) {
        self.title = title
        self.filter = filter
    }

    var body: some View {
        let list = store.sorted(store.records.filter(filter), by: .artist)
        RecordGrid(records: list) {
            Text("\(list.count) \(list.count == 1 ? "record" : "records")")
                .font(.subheadline).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
        }
        .navigationTitle(title)
    }
}

struct ShelfListView: View {
    let shelf: Shelf
    @Environment(ShelfStore.self) private var store

    var body: some View {
        let list = store.records(in: shelf)
        Group {
            if list.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: shelf.symbol, description: Text(emptyText))
            } else {
                RecordGrid(records: list) {
                    Text("\(list.count) \(list.count == 1 ? "record" : "records")")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                }
            }
        }
        .navigationTitle(shelf.title)
    }

    private var emptyTitle: String {
        switch shelf {
        case .favourites: "No Favourites Yet"
        case .needsCheck: "All Verified"
        case .mostPlayed: "No Plays Yet"
        default: "Nothing Here"
        }
    }

    private var emptyText: String {
        switch shelf {
        case .favourites: "Touch and hold any cover to add it."
        case .needsCheck: "Every record's details are confirmed."
        case .mostPlayed: "Spin a record or log a play to start your history."
        default: ""
        }
    }
}
