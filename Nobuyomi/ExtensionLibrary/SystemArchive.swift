import Darwin
import Foundation

/// Comic archives with no Swift reader in Kura (CBR and RAR, CB7 and 7z, CBT and tar), read with
/// libarchive, which iOS itself carries. It is opened when first needed; where it can't be, those
/// files say so instead of showing pages.
nonisolated enum SystemArchive {
    static let types: Set<String> = ["cbr", "rar", "cb7", "7z", "cbt", "tar"]

    nonisolated enum Failure: LocalizedError {
        case unavailable
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .unavailable: String(localized: "This device can't open this kind of archive.")
            case let .unreadable(name): String(localized: "\(name) couldn't be read.")
            }
        }
    }

    private typealias New = @convention(c) () -> OpaquePointer?
    private typealias Setup = @convention(c) (OpaquePointer?) -> Int32
    private typealias Open = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, Int) -> Int32
    private typealias NextHeader = @convention(c) (OpaquePointer?, UnsafeMutablePointer<OpaquePointer?>?) -> Int32
    private typealias Pathname = @convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?
    private typealias ReadData = @convention(c) (OpaquePointer?, UnsafeMutableRawPointer?, Int) -> Int

    private struct Library: @unchecked Sendable {
        let new: New
        let formats: Setup
        let filters: Setup
        let open: Open
        let next: NextHeader
        let pathname: Pathname
        let read: ReadData
        let free: Setup
    }

    private static let library: Library? = {
        guard let handle = dlopen("/usr/lib/libarchive.2.dylib", RTLD_NOW) ?? dlopen("libarchive.2.dylib", RTLD_NOW) else {
            return nil
        }
        func symbol<Function>(_ name: String, as type: Function.Type) -> Function? {
            dlsym(handle, name).map { unsafeBitCast($0, to: type) }
        }
        guard let new = symbol("archive_read_new", as: New.self),
              let formats = symbol("archive_read_support_format_all", as: Setup.self),
              let filters = symbol("archive_read_support_filter_all", as: Setup.self),
              let open = symbol("archive_read_open_filename", as: Open.self),
              let next = symbol("archive_read_next_header", as: NextHeader.self),
              let pathname = symbol("archive_entry_pathname_utf8", as: Pathname.self)
                ?? symbol("archive_entry_pathname", as: Pathname.self),
              let read = symbol("archive_read_data", as: ReadData.self),
              let free = symbol("archive_read_free", as: Setup.self) else { return nil }
        return Library(new: new, formats: formats, filters: filters, open: open, next: next, pathname: pathname, read: read, free: free)
    }()

    static var isAvailable: Bool { library != nil }

    /// Goes through the archive's entries; `visit` gets each one's path and a way to read its data,
    /// and returns whether to go on.
    private static func walk(_ file: URL, _ visit: (String, () throws -> Data) throws -> Bool) throws {
        guard let library else { throw Failure.unavailable }
        guard let archive = library.new() else { throw Failure.unavailable }
        defer { _ = library.free(archive) }
        _ = library.formats(archive)
        _ = library.filters(archive)
        // ARCHIVE_OK is 0 and ARCHIVE_WARN -20; anything lower is a failure.
        guard file.withUnsafeFileSystemRepresentation({ library.open(archive, $0, 64 * 1024) }) >= -20 else {
            throw Failure.unreadable(file.lastPathComponent)
        }
        var entry: OpaquePointer?
        while true {
            let status = library.next(archive, &entry)
            if status == 1 { return } // ARCHIVE_EOF
            guard status >= -20 else { throw Failure.unreadable(file.lastPathComponent) }
            guard let pointer = library.pathname(entry) else { continue }
            let path = String(cString: pointer)
            let readData: () throws -> Data = {
                var data = Data()
                var buffer = [UInt8](repeating: 0, count: 64 * 1024)
                while true {
                    let count = buffer.withUnsafeMutableBytes { library.read(archive, $0.baseAddress, $0.count) }
                    if count == 0 { break }
                    guard count > 0 else { throw Failure.unreadable(file.lastPathComponent) }
                    data.append(contentsOf: buffer.prefix(count))
                }
                return data
            }
            guard try visit(path, readData) else { return }
        }
    }

    /// The paths of the archive's files, folders left out.
    static func names(in file: URL) throws -> [String] {
        var names: [String] = []
        try walk(file) { path, _ in
            if !path.hasSuffix("/") { names.append(path) }
            return true
        }
        return names
    }

    /// One file of the archive. RAR and 7z archives are often solid, so reaching a late page means
    /// unpacking every page before it: the first page read unpacks the whole archive into the
    /// cache, and later pages come from there.
    static func data(of name: String, in file: URL) throws -> Data {
        let folder = try unpacked(file)
        let indexData = try Data(contentsOf: folder.appendingPathComponent("index.json"))
        let index = (try? JSONDecoder().decode([String: String].self, from: indexData)) ?? [:]
        guard let stored = index[name] else { throw CocoaError(.fileNoSuchFile) }
        return try Data(contentsOf: folder.appendingPathComponent(stored))
    }

    private static let unpacking = NSLock()

    /// A name for the archive as it is now: its path, size and date, hashed (djb2).
    static func cacheKey(_ file: URL) -> String {
        let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let stamp = "\(file.path)|\(values?.fileSize ?? 0)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        return String(stamp.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }, radix: 36)
    }

    private static func unpacked(_ file: URL) throws -> URL {
        let key = cacheKey(file)
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Archives", isDirectory: true)
        let folder = caches.appendingPathComponent(key, isDirectory: true)
        unpacking.lock()
        defer { unpacking.unlock() }
        if FileManager.default.fileExists(atPath: folder.appendingPathComponent("index.json").path) { return folder }
        // Keep only a few unpacked archives.
        let old = (try? FileManager.default.contentsOfDirectory(at: caches, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for stale in old.sorted(by: { modified($0) > modified($1) }).dropFirst(3) { try? FileManager.default.removeItem(at: stale) }
        let scratch = caches.appendingPathComponent(key + ".partial", isDirectory: true)
        try? FileManager.default.removeItem(at: scratch)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        var index: [String: String] = [:]
        try walk(file) { path, read in
            guard !path.hasSuffix("/") else { return true }
            let stored = String(index.count)
            try read().write(to: scratch.appendingPathComponent(stored))
            index[path] = stored
            return true
        }
        try JSONEncoder().encode(index).write(to: scratch.appendingPathComponent("index.json"))
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.moveItem(at: scratch, to: folder)
        return folder
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}
