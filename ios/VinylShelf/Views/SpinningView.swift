import SwiftUI

struct SpinningView: View {
    @Environment(ShelfStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns
    @State private var pick: Record?
    @State private var riffle: Record?
    @State private var tick = 0
    @State private var landed = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let r = store.spinning {
                        nowSpinning(r)
                    } else {
                        pickForMe
                    }
                    recent
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .navigationTitle("Spinning")
            .shelfDestinations(ns)
            .sensoryFeedback(.impact(weight: .light), trigger: tick)
            .sensoryFeedback(.success, trigger: landed)
        }
    }

    // MARK: Now spinning

    private func nowSpinning(_ r: Record) -> some View {
        let tint = Art.colour(for: r)
        return VStack(spacing: 18) {
            NavigationLink(value: Route.record(r.id)) {
                ZStack(alignment: .leading) {
                    DiscView(label: tint.mix(with: .white, by: 0.2), spinning: true)
                        .frame(width: 196, height: 196)
                        .offset(x: 100)
                    CoverView(record: r, cornerRadius: 8, full: true)
                        .frame(width: 210, height: 210)
                        .shadow(color: .black.opacity(0.3), radius: 18, y: 10)
                }
                .frame(width: 300, height: 210, alignment: .leading)
                .zoomSource(id: r.id, in: ns)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Now spinning: \(r.title) by \(r.artist)")

            VStack(spacing: 4) {
                Text(r.title).font(.title2.bold()).fontDesign(.serif).multilineTextAlignment(.center)
                Text(r.artist).font(.headline).foregroundStyle(.secondary)
                if let started = store.spinStarted {
                    Text("On the turntable since \(started.formatted(date: .omitted, time: .shortened))")
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
            }

            HStack(spacing: 12) {
                Button {
                    store.stopSpinning()
                } label: {
                    Label("Done", systemImage: "checkmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
                Button {
                    store.stopSpinning(log: false)
                } label: {
                    Text("Cancel").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
            Text("Done logs the play. Cancel takes it off without logging.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.08)], startPoint: .top, endPoint: .bottom))
        }
    }

    // MARK: Pick for me

    private var pickForMe: some View {
        VStack(spacing: 16) {
            if let shown = riffle ?? pick {
                NavigationLink(value: Route.record(shown.id)) {
                    VStack(spacing: 10) {
                        CoverView(record: shown, cornerRadius: 10, full: riffle == nil)
                            .frame(maxWidth: 240)
                            .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                            .zoomSource(id: shown.id, in: ns)
                            .id(shown.id)
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                    removal: .move(edge: .leading).combined(with: .opacity)))
                        VStack(spacing: 2) {
                            Text(shown.title).font(.title3.bold()).fontDesign(.serif).multilineTextAlignment(.center)
                            Text(shown.artist).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(riffle != nil)

                if riffle == nil {
                    HStack(spacing: 12) {
                        Button {
                            store.spin(shown.id)
                            pick = nil
                        } label: {
                            Label("Spin This", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Art.colour(for: shown))
                        Button { shuffle() } label: {
                            Label("Another", systemImage: "shuffle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .controlSize(.large)
                }
            } else {
                ContentUnavailableView {
                    Label("Nothing on the Turntable", systemImage: "opticaldisc")
                } description: {
                    Text("Spin a record from the shelf, or let the shelf choose. Picks favour records you haven't played in a while.")
                } actions: {
                    Button { shuffle() } label: {
                        Label("Pick for Me", systemImage: "shuffle")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func shuffle() {
        guard let final = store.pick(excluding: pick?.id) else { return }
        if reduceMotion {
            pick = final
            landed += 1
            return
        }
        Task {
            for _ in 0..<7 {
                withAnimation(.snappy(duration: 0.12)) { riffle = store.records.randomElement() }
                tick += 1
                try? await Task.sleep(for: .milliseconds(110))
            }
            withAnimation(.spring(duration: 0.4, bounce: 0.3)) {
                riffle = nil
                pick = final
            }
            landed += 1
        }
    }

    // MARK: Recently played

    @ViewBuilder private var recent: some View {
        let items = Array(store.recentlyPlayed.prefix(12))
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Recently Played").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(items, id: \.record.id) { item in
                            NavigationLink(value: Route.record(item.record.id)) {
                                VStack(alignment: .leading, spacing: 4) {
                                    CoverView(record: item.record).frame(width: 120, height: 120)
                                        .zoomSource(id: item.record.id, in: ns)
                                    Text(item.record.title).font(.footnote.weight(.semibold)).lineLimit(1)
                                    Text(item.date.formatted(.relative(presentation: .named)))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(width: 120)
                            }
                            .buttonStyle(.plain)
                            .recordActions(item.record)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -16)
                .contentMargins(.horizontal, 16, for: .scrollContent)
            }
        }
    }
}
