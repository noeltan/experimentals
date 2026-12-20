import SwiftUI
import Charts

struct CollectionView: View {
    @Environment(ShelfStore.self) private var store
    @Namespace private var ns

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 0) {
                        stat(store.records.count, "Records")
                        Divider()
                        stat(store.artistCount, "Artists")
                        Divider()
                        stat(store.playsThisMonth, "Plays This Month")
                    }
                    .padding(.vertical, 8)
                }

                Section("By Category") {
                    Chart(store.categories, id: \.self) { c in
                        let n = store.records.filter { $0.category == c }.count
                        BarMark(x: .value("Records", n), y: .value("Category", CategoryStyle(c).short))
                            .foregroundStyle(CategoryStyle(c).color.gradient)
                            .cornerRadius(4)
                            .annotation(position: .trailing) {
                                Text("\(n)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            }
                    }
                    .chartXAxis(.hidden)
                    .frame(height: CGFloat(store.categories.count) * 34)
                    .padding(.vertical, 8)
                    .accessibilityLabel("Records by category")

                    ForEach(store.categories, id: \.self) { c in
                        NavigationLink(value: Route.category(c)) {
                            Label {
                                Text(c)
                            } icon: {
                                Circle().fill(CategoryStyle(c).color).frame(width: 10, height: 10)
                            }
                        }
                        .badge(store.records.filter { $0.category == c }.count)
                    }
                }

                Section("Shelves") {
                    ForEach(Shelf.allCases) { shelf in
                        NavigationLink(value: Route.shelf(shelf)) {
                            HStack(spacing: 12) {
                                Image(systemName: shelf.symbol)
                                    .foregroundStyle(.white)
                                    .font(.footnote.weight(.semibold))
                                    .frame(width: 28, height: 28)
                                    .background(shelf.tint, in: .rect(cornerRadius: 7, style: .continuous))
                                Text(shelf.title)
                                Spacer()
                                Fan(records: Array(store.records(in: shelf).prefix(3)))
                            }
                        }
                        .badge(store.records(in: shelf).count)
                    }
                }
            }
            .navigationTitle("Collection")
            .shelfDestinations(ns)
        }
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text("\(n)")
                .font(.largeTitle.bold())
                .fontDesign(.rounded)
                .contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Three covers fanned out, as a thumbnail for a shelf.
private struct Fan: View {
    let records: [Record]
    var body: some View {
        ZStack {
            ForEach(Array(records.enumerated().reversed()), id: \.element.id) { i, r in
                CoverView(record: r, cornerRadius: 3)
                    .frame(width: 30, height: 30)
                    .rotationEffect(.degrees(Double(i) * 8))
                    .offset(x: CGFloat(i) * 9)
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
        }
        .frame(width: 52, alignment: .leading)
        .accessibilityHidden(true)
    }
}
