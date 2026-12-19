import SwiftUI
import UniformTypeIdentifiers

/// Settings > Backup & Restore: one file with everything, daily automatic copies, and restoring
/// Nobuyomi, Mihon and Aniyomi backups.
struct ExtensionBackupView<OlderBackups: View>: View {
    /// The screen for backups made before version 0.5.
    let olderBackups: OlderBackups

    @AppStorage("nobu_automatic_backups") private var makesAutomatic = true
    @State private var isWorking = false
    @State private var export: BackupFile?
    @State private var isExporting = false
    @State private var isImporting = false
    /// A chosen file, waiting for how to restore it.
    @State private var pending: Data?
    @State private var summary: BackupRestoreSummary?
    @State private var failure: String?
    @State private var automatic: [URL] = []

    var body: some View {
        List {
            Section {
                Button {
                    Task { await make() }
                } label: {
                    HStack {
                        Label("Create Backup", sumi: "square.and.arrow.up")
                        Spacer()
                        if isWorking { ProgressView() }
                    }
                }
                .disabled(isWorking)
                Button {
                    isImporting = true
                } label: {
                    Label("Restore from a File", sumi: "square.and.arrow.down")
                }
                .disabled(isWorking)
            } footer: {
                Text("A backup has your Library and categories, History, Updates, bookmarks, read marks, tracker links, repositories and settings. Downloads, extensions and sign-ins aren't in it. Mihon and Aniyomi backups (.tachibk) can be restored too.")
            }

            Section {
                Toggle("Back Up Every Day", isOn: $makesAutomatic)
                ForEach(automatic, id: \.self) { file in
                    Button {
                        read(file)
                    } label: {
                        HStack {
                            Text(file.deletingPathExtension().lastPathComponent)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(sumi: "arrow.counterclockwise")
                        }
                    }
                }
            } header: {
                Text("Automatic Backups")
            } footer: {
                Text("The last five are kept in Files, under On My iPhone > Nobuyomi > Backups. Copy one elsewhere before deleting the app.")
            }

            Section {
                NavigationLink {
                    olderBackups
                } label: {
                    Text("Older Backups (.nobubackup)")
                }
            }
        }
        .sumiList()
        .navigationTitle("Backup & Restore")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { automatic = ExtensionBackups.automaticBackups }
        .fileExporter(
            isPresented: $isExporting,
            document: export,
            contentType: .json,
            defaultFilename: ExtensionBackups.fileName()
        ) { result in
            if case .failure(let error) = result { failure = error.localizedDescription }
            export = nil
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json, .gzip, .data, .item]) { result in
            switch result {
            case .success(let file): read(file)
            case .failure(let error): failure = error.localizedDescription
            }
        }
        .confirmationDialog(
            "Restore this backup?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible
        ) {
            Button("Add to What's Here") { restore(replacing: false) }
            Button("Replace Library and History", role: .destructive) { restore(replacing: true) }
            Button("Cancel", role: .cancel) { pending = nil }
        }
        .alert("Couldn't complete that", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
        .sheet(item: $summary) { RestoreSummaryView(summary: $0) }
    }

    private func make() async {
        isWorking = true
        defer { isWorking = false }
        do {
            export = BackupFile(data: try ExtensionBackups.data(try await ExtensionBackups.make()))
            isExporting = true
        } catch {
            failure = error.localizedDescription
        }
    }

    private func read(_ file: URL) {
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
        do {
            pending = try Data(contentsOf: file)
        } catch {
            failure = error.localizedDescription
        }
    }

    private func restore(replacing: Bool) {
        guard let data = pending else { return }
        pending = nil
        Task {
            isWorking = true
            defer { isWorking = false }
            do {
                summary = try await ExtensionBackups.restore(data, replacing: replacing)
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

private struct RestoreSummaryView: View {
    let summary: BackupRestoreSummary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Titles", value: "\(summary.titles)")
                    LabeledContent("New Categories", value: "\(summary.categories)")
                    LabeledContent("History", value: "\(summary.history)")
                    LabeledContent("Tracker Links", value: "\(summary.trackerLinks)")
                }
                if !summary.missing.isEmpty {
                    Section {
                        ForEach(summary.missing, id: \.self) { Text($0) }
                    } header: {
                        Text("Extensions to Install")
                    } footer: {
                        Text("Their titles are in your Library and open once these are installed in Browse.")
                    }
                }
                ForEach(summary.notes, id: \.self) { note in
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .sumiList()
            .navigationTitle("Restored")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// A backup on its way to a file.
nonisolated struct BackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
