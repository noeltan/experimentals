import SwiftUI

struct RecordDetailView: View {
    let id: Int

    @Environment(ShelfStore.self) private var store
    @Environment(\.verticalSizeClass) private var vSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var discOut = false
    @State private var editing = false
    @State private var favouriteBounce = 0

    var body: some View {
        if let record = store.record(id) {
            content(record)
        } else {
            ContentUnavailableView("Record Not Found", systemImage: "opticaldisc")
        }
    }

    private func content(_ record: Record) -> some View {
        let tint = Art.colour(for: record)
        let spinning = store.spinning?.id == record.id
        return ScrollView {
            Group {
                if vSize == .compact {
                    HStack(alignment: .top, spacing: 32) {
                        hero(record, tint: tint, spinning: spinning).frame(maxWidth: 360)
                        info(record, tint: tint, spinning: spinning)
                    }
                } else {
                    VStack(spacing: 24) {
                        hero(record, tint: tint, spinning: spinning)
                        info(record, tint: tint, spinning: spinning)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 32)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background {
            LinearGradient(stops: [.init(color: tint.opacity(0.85), location: 0),
                                   .init(color: tint.opacity(0.25), location: 0.35),
                                   .init(color: Color(.systemBackground), location: 0.6)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                RecordShareLink(record: record, label: "Share")
                Button("Edit") { editing = true }
            }
        }
        .sheet(isPresented: $editing) { EditRecordView(record: record) }
        .onAppear {
            if reduceMotion { discOut = true } else {
                withAnimation(.spring(duration: 0.7, bounce: 0.25).delay(0.25)) { discOut = true }
            }
        }
    }

    // MARK: Hero

    private func hero(_ record: Record, tint: Color, spinning: Bool) -> some View {
        GeometryReader { geo in
            let side = min(geo.size.width / 1.22, 400)
            ZStack(alignment: .leading) {
                DiscView(label: tint.mix(with: .white, by: 0.2), spinning: spinning)
                    .frame(width: side * 0.94, height: side * 0.94)
                    .offset(x: discOut ? side * 0.25 : side * 0.04)
                CoverView(record: record, cornerRadius: 8, full: true)
                    .frame(width: side, height: side)
                    .shadow(color: tint.mix(with: .black, by: 0.5).opacity(0.5), radius: 24, y: 12)
            }
            .frame(width: side * 1.25, height: side, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(1.22, contentMode: .fit)
        .padding(.top, 8)
    }

    // MARK: Info

    private func info(_ record: Record, tint: Color, spinning: Bool) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(record.title)
                    .font(.title.bold())
                    .fontDesign(.serif)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                NavigationLink(value: Route.artist(record.artist)) {
                    Text(record.artist).font(.title3.weight(.semibold))
                }
                .tint(tint.mix(with: .primary, by: 0.15))
                .accessibilityHint("Shows all records by this artist")
                NavigationLink(value: Route.category(record.category)) {
                    Text(record.category).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            actions(record, tint: tint, spinning: spinning)
            pressing(record)
            plays(record)
        }
    }

    private func actions(_ record: Record, tint: Color, spinning: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                spinning ? store.stopSpinning() : store.spin(record.id)
            } label: {
                Label(spinning ? "Done Playing" : "Spin This", systemImage: spinning ? "stop.fill" : "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(tint)
            .sensoryFeedback(.impact(weight: .medium), trigger: spinning)

            Button {
                store.toggleFavourite(record.id)
                favouriteBounce += 1
            } label: {
                Image(systemName: store.isFavourite(record.id) ? "heart.fill" : "heart")
                    .font(.headline)
                    .foregroundStyle(store.isFavourite(record.id) ? Color.pink : Color.primary)
                    .symbolEffect(.bounce, value: favouriteBounce)
                    .frame(width: 30)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .sensoryFeedback(.success, trigger: favouriteBounce)
            .accessibilityLabel(store.isFavourite(record.id) ? "Unfavourite" : "Favourite")
        }
        .controlSize(.large)
    }

    // MARK: Pressing

    private func pressing(_ record: Record) -> some View {
        let p = Pressing(notes: record.notes)
        return Card(title: "Pressing") {
            if let v = p.label { row("Label", v) }
            if let v = p.catalogue { row("Catalogue No.", v) }
            if let v = p.year { row("Year", v) }
            if !p.format.isEmpty { row("Format", p.format.joined(separator: " · ")) }
            if !p.edition.isEmpty { row("Edition", p.edition.joined(separator: " · ")) }
            if p.obi { row("Obi", "Yes") }
            if !record.notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Notes").foregroundStyle(.secondary)
                    Text(record.notes)
                }
                .font(.subheadline)
                .padding(.vertical, 10)
                Divider()
            } else if p.isEmpty {
                Text("No pressing details yet. Tap Edit to add some.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(.vertical, 10)
                Divider()
            }
            status(record)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            LabeledContent(label, value: value)
                .font(.subheadline)
                .padding(.vertical, 10)
            Divider()
        }
    }

    private func status(_ record: Record) -> some View {
        HStack {
            if record.needsCheck {
                Label("Details to confirm", systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                Spacer()
                Button("Mark as Verified") { store.markVerified(record.id) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            } else {
                Label("Details confirmed", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Spacer()
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(.vertical, 10)
        .sensoryFeedback(.success, trigger: record.needsCheck)
    }

    // MARK: Plays

    private func plays(_ record: Record) -> some View {
        let dates = store.plays(record.id)
        return Card(title: "Plays") {
            HStack {
                Text(summary(dates)).font(.subheadline)
                Spacer()
                Button("Log a Play", systemImage: "plus.circle.fill") { store.logPlay(record.id) }
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.vertical, 10)
            ForEach(dates.prefix(5), id: \.self) { d in
                Divider()
                HStack {
                    Text(d, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                    Spacer()
                    Text(d, format: .dateTime.hour().minute()).foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .padding(.vertical, 8)
                .contextMenu {
                    Button("Delete Play", systemImage: "trash", role: .destructive) { store.removePlay(record.id, at: d) }
                }
            }
        }
        .sensoryFeedback(.success, trigger: dates.count)
    }

    private func summary(_ dates: [Date]) -> String {
        guard let last = dates.first else { return "Not played yet" }
        let times = dates.count == 1 ? "Played once" : "Played \(dates.count) times"
        return "\(times) · last \(last.formatted(.relative(presentation: .named)))"
    }
}

/// Grouped section on a material card, for content over the tinted background.
struct Card<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .background(.regularMaterial, in: .rect(cornerRadius: 12, style: .continuous))
        }
    }
}
