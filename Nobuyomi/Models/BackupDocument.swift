import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Custom UTType for Nobuyomi Backup Files natively configured.
    nonisolated static let nobuBackup = UTType(exportedAs: "Na.Shojoian.Nobu.backup", conformingTo: .data)
    nonisolated static let aidokuBackup = UTType(importedAs: "Na.Shojoian.Nobu.aidoku.backup", conformingTo: .data)
    nonisolated static let paperbackBackup = UTType(importedAs: "Na.Shojoian.Nobu.paperback.backup", conformingTo: .zip)
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.nobuBackup, .aidokuBackup, .paperbackBackup] }

    var fileURL: URL?

    init(url: URL) {
        self.fileURL = url
    }

    init(configuration: ReadConfiguration) throws {
        // When reading from the file importer, the system temporarily provides access to this URL
        // We will just store it so the BackupManager can process it. 
        // FileDocument expects data extraction here, but because we are dealing with SQLite databases,
        // it's much safer to pass the URL to GRDB directly instead of loading an entire database into RAM as Data.
        // SwiftUI's fileImporter can just provide the URL directly, so we might not even strictly *need* FileDocument for reading,
        // but it is useful for standardizing the type.
        self.fileURL = nil
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let url = fileURL else {
            throw CocoaError(.fileWriteUnknown)
        }
        return try FileWrapper(url: url, options: .immediate)
    }
}
