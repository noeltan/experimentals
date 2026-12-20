import SwiftUI

@main
struct VinylShelfApp: App {
    @State private var store = ShelfStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}

enum AppTab: String, Hashable {
    case library, spinning, collection, search
}

struct RootView: View {
    @Environment(ShelfStore.self) private var store
    @SceneStorage("selectedTab") private var tab: AppTab = .library

    var body: some View {
        TabView(selection: $tab) {
            Tab("Library", systemImage: "square.grid.2x2.fill", value: AppTab.library) {
                LibraryView()
            }
            Tab("Spinning", systemImage: "opticaldisc", value: AppTab.spinning) {
                SpinningView()
            }
            .badge(store.spinning == nil ? 0 : 1)
            Tab("Collection", systemImage: "chart.bar.xaxis", value: AppTab.collection) {
                CollectionView()
            }
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                SearchView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
