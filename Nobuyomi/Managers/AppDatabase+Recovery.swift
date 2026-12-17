import Foundation

// Recovery from a database that won't open: moving it aside so a new one can be made.
extension AppDatabase {
    /// The database's own file and the two SQLite keeps beside it while it is open.
    static let fileNames = ["NobuyomiLibrary.sqlite", "NobuyomiLibrary.sqlite-wal", "NobuyomiLibrary.sqlite-shm"]

    /// Moves the database's files into a dated folder in Files (On My iPhone > Nobuyomi > Damaged
    /// Database), so the next `open()` makes a new one. Saved titles, history and backups are in other
    /// files and stay. Returns the folder.
    static func setAside() throws -> URL {
        // The open database's files are in use; only one that failed to open is moved.
        guard !isOpen else { throw CocoaError(.fileWriteNoPermission) }
        let fileManager = FileManager.default
        let directory = try productionDirectory(fileManager)
        let documents = try fileManager.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let destination = documents
            .appendingPathComponent("Damaged Database", isDirectory: true)
            .appendingPathComponent(formatter.string(from: Date()), isDirectory: true)
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        for name in fileNames {
            let file = directory.appendingPathComponent(name)
            guard fileManager.fileExists(atPath: file.path) else { continue }
            try fileManager.moveItem(at: file, to: destination.appendingPathComponent(name))
        }
        return destination
    }

    /// Where the database lives outside UI tests.
    static func productionDirectory(_ fileManager: FileManager) throws -> URL {
        let appSupportURL = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        #if DEBUG
        return appSupportURL.appendingPathComponent(
            UITestLaunchConfiguration.productionDatabaseDirectoryName,
            isDirectory: true
        )
        #else
        return appSupportURL.appendingPathComponent("Database", isDirectory: true)
        #endif
    }
}
