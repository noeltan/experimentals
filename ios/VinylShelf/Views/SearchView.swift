import SwiftUI

struct SearchView: View {
    @Environment(ShelfStore.self) private var store
    @Namespace private var ns
    @State private var query = ""
    @State private var scope: String = "All"
    @AppStorage("recentSearches") private var recentRaw = ""

    private var recents: [String] { recentRaw.split(separator: "\n").map(String.init) }

    private var results: [Record] {
        let base = store.records.filter { scope == "All" || $0.category == scope }
        return store.sorted(base.filter { $0.matches(query) }, by: .artist)
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    suggestions
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .listRowSeparator(.hidden)
                } else {
                    Section("\(results.count) \(results.count == 1 ? "Record" : "Records")") {
                        ForEach(results) { r in
                            NavigationLink(value: Route.record(r.id)) {
                                RecordRow(record: r, highlight: query)
                            }
                            .recordActions(r)
                            .swipeActions(edge: .leading) {
                                Button("Log Play", systemImage: "plus.circle") { store.logPlay(r.id) }.tint(.green)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(store.isFavourite(r.id) ? "Unfavourite" : "Favourite",
                                       systemImage: store.isFavourite(r.id) ? "heart.slash" : "heart") {
                                    store.toggleFavourite(r.id)
                                }
                                .tint(.pink)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Search")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Artists, titles, pressings")
            .searchScopes($scope, activation: .onSearchPresentation) {
                Text("All").tag("All")
                ForEach(store.categories, id: \.self) { Text(CategoryStyle($0).short).tag($0) }
            }
            .onSubmit(of: .search) { remember(query) }
            .shelfDestinations(ns)
        }
    }

    @ViewBuilder private var suggestions: some View {
        if !recents.isEmpty {
            Section {
                ForEach(recents, id: \.self) { term in
                    Button { query = term } label: {
                        Label(term, systemImage: "clock.arrow.circlepath").foregroundStyle(.primary)
                    }
                }
            } header: {
                HStack {
                    Text("Recent")
                    Spacer()
                    Button("Clear") { recentRaw = "" }.font(.caption).textCase(nil)
                }
            }
        }
        Section("Try") {
            ForEach(["obi", "TBM", "Record Store Day", "2LP", "reissue", "box set"], id: \.self) { term in
                Button { query = term } label: {
                    Label(term, systemImage: "magnifyingglass").foregroundStyle(.primary)
                }
            }
        }
        Section("Shelves") {
            ForEach([Shelf.favourites, .needsCheck, .withObi]) { shelf in
                NavigationLink(value: Route.shelf(shelf)) {
                    Label(shelf.title, systemImage: shelf.symbol)
                }
                .badge(store.records(in: shelf).count)
            }
        }
    }

    private func remember(_ term: String) {
        let t = term.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        recentRaw = ([t] + recents.filter { $0.caseInsensitiveCompare(t) != .orderedSame }).prefix(6).joined(separator: "\n")
    }
}
