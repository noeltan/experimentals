import SwiftUI

struct EditRecordView: View {
    let record: Record
    @Environment(ShelfStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var artist = ""
    @State private var title = ""
    @State private var category = ""
    @State private var notes = ""
    @State private var verified = true
    @State private var loaded = false

    private var dirty: Bool {
        artist != record.artist || title != record.title || category != record.category
            || notes != record.notes || verified == record.needsCheck
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        CoverView(record: record, cornerRadius: 6).frame(width: 72, height: 72)
                        VStack(alignment: .leading) {
                            Text(title.isEmpty ? "Untitled" : title).font(.headline).fontDesign(.serif)
                            Text(artist).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Record") {
                    TextField("Artist", text: $artist)
                    TextField("Title", text: $title)
                    Picker("Category", selection: $category) {
                        ForEach(store.categories, id: \.self) { Text($0).tag($0) }
                    }
                }
                Section {
                    TextField("Label, catalogue no., year, edition…", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Pressing Notes")
                } footer: {
                    Text("Write it the way it reads on the sleeve, e.g. \"TBM-19, 1973, 180g reissue with obi\". The record page picks out label, catalogue number, year, format and obi automatically.")
                }
                Section {
                    Toggle("Details Verified", isOn: $verified)
                } footer: {
                    Text("Turn off for records whose edition or pressing you still need to check.")
                }
            }
            .navigationTitle("Edit Record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.update(record.id,
                                     artist: artist.trimmingCharacters(in: .whitespacesAndNewlines),
                                     title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                     category: category,
                                     notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                                     needsCheck: !verified)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!dirty || artist.trimmingCharacters(in: .whitespaces).isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .interactiveDismissDisabled(dirty)
            .onAppear {
                guard !loaded else { return }
                loaded = true
                artist = record.artist
                title = record.title
                category = record.category
                notes = record.notes
                verified = !record.needsCheck
            }
        }
    }
}
