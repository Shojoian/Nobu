import Foundation
import WasmKit
import WasmParser

/// One loaded Aidoku source: its WebAssembly code, run by WasmKit, and the exports the app calls
/// (aidoku-rs's `register_source!`). Only used on its worker's thread (AidokuRuntime).
nonisolated final class AidokuSource: AidokuMemory, @unchecked Sendable {
    nonisolated enum Failure: LocalizedError {
        case unsupported(String)
        case message(String)
        case code(Int32)
        case invalid

        var errorDescription: String? {
            switch self {
            case .unsupported:
                return String(localized: "This source doesn't support that.")
            case let .message(text):
                return text
            case let .code(code):
                switch code {
                case -2: return String(localized: "This source doesn't support that.")
                case -3: return String(localized: "The source's site didn't answer.")
                case -4: return String(localized: "The source couldn't read its site's page.")
                case -5, -6: return String(localized: "This source needs a feature Kura doesn't have yet.")
                default: return String(localized: "The source stopped with an error (\(code)).")
                }
            case .invalid:
                return String(localized: "The source answered with data Kura couldn't read.")
            }
        }
    }

    let id: String
    let manifest: AidokuSourceManifest
    let host: AidokuHost
    let exports: Set<String>
    private let store: Store
    private let instance: Instance
    private let memory: WasmKit.Memory

    init(folder: URL, manifest: AidokuSourceManifest, defaults: AidokuDefaults, userAgent: String, session: URLSession) throws {
        let code = try Data(contentsOf: folder.appendingPathComponent("main.wasm"))
        let module = try parseWasm(bytes: [UInt8](code))
        let host = AidokuHost(sourceID: manifest.info.id, defaults: defaults, userAgent: userAgent, session: session)
        let store = Store(engine: Engine())
        var imports = Imports()
        for entry in module.imports {
            guard case let .function(index) = entry.descriptor, Int(index) < module.types.count else { continue }
            let type = module.types[Int(index)]
            let moduleName = entry.module
            let name = entry.name
            imports.define(module: moduleName, name: name, Function(store: store, type: type) { [weak host] _, arguments in
                let answer = host?.call(moduleName, name, arguments.map(AidokuSource.number)) ?? .int(-1)
                return AidokuSource.values(answer, for: type.results)
            })
        }
        let instance = try module.instantiate(store: store, imports: imports)
        guard let memory = instance.exports[memory: "memory"] else { throw Failure.invalid }
        id = manifest.info.id
        self.manifest = manifest
        self.host = host
        self.store = store
        self.instance = instance
        self.memory = memory
        exports = Set(module.exports.map(\.name))
        host.memory = self
        if exports.contains("start") { _ = try invoke("start", []) }
        host.reset()
    }

    // MARK: - Values between the app and the source

    private static func number(_ value: Value) -> Double {
        switch value {
        case let .i32(bits): return Double(Int32(bitPattern: bits))
        case let .i64(bits): return Double(Int64(bitPattern: bits))
        case let .f32(bits): return Double(Float(bitPattern: bits))
        case let .f64(bits): return Double(bitPattern: bits)
        default: return 0
        }
    }

    private static func values(_ answer: AidokuHost.Answer, for results: [ValueType]) -> [Value] {
        guard let type = results.first else { return [] }
        let integer: Int64
        let float: Double
        switch answer {
        case .none:
            integer = 0
            float = 0
        case let .int(value):
            integer = value
            float = Double(value)
        case let .float(value):
            integer = value.isFinite ? Int64(value) : 0
            float = value
        }
        switch type {
        case .i32: return [.i32(UInt32(truncatingIfNeeded: integer))]
        case .i64: return [.i64(UInt64(bitPattern: integer))]
        case .f32: return [.f32(Float(float).bitPattern)]
        case .f64: return [.f64(float.bitPattern)]
        default: return [.i32(0)]
        }
    }

    func read(_ pointer: Int32, _ count: Int32) -> [UInt8]? {
        guard count >= 0 else { return nil }
        guard count > 0 else { return [] }
        let start = Int(UInt32(bitPattern: pointer))
        let length = Int(count)
        guard start + length <= memory.data.count else { return nil }
        return memory.withUnsafeMutableBufferPointer(offset: UInt(start), count: length) { [UInt8]($0) }
    }

    func write(_ bytes: [UInt8], at pointer: Int32) -> Bool {
        guard !bytes.isEmpty else { return true }
        let start = Int(UInt32(bitPattern: pointer))
        guard start + bytes.count <= memory.data.count else { return false }
        memory.withUnsafeMutableBufferPointer(offset: UInt(start), count: bytes.count) { $0.copyBytes(from: bytes) }
        return true
    }

    private func invoke(_ name: String, _ arguments: [Int32]) throws -> Int32 {
        guard let function = instance.exports[function: name] else { throw Failure.unsupported(name) }
        let parameters = function.type.parameters
        let values: [Value] = arguments.enumerated().map { index, argument in
            index < parameters.count && parameters[index] == .i64
                ? .i64(UInt64(bitPattern: Int64(argument))) : .i32(UInt32(bitPattern: argument))
        }
        let results = try function.invoke(values)
        guard case let .i32(bits)? = results.first else { return 0 }
        return Int32(bitPattern: bits)
    }

    /// The postcard bytes a call returned, after freeing them in the source.
    private func result(_ pointer: Int32) throws -> [UInt8] {
        guard pointer > 0 else { throw Failure.code(pointer) }
        defer { if exports.contains("free_result") { _ = try? invoke("free_result", [pointer]) } }
        guard let header = read(pointer, 12), header.count == 12 else { throw Failure.invalid }
        let length = AidokuHost.int32(header, at: 0)
        if length == -1 {
            let total = AidokuHost.int32(header, at: 8)
            let message = total > 12 ? read(pointer &+ 12, total - 12) : []
            throw Failure.message(message.flatMap { String(bytes: $0, encoding: .utf8) } ?? String(localized: "The source stopped with an error."))
        }
        guard length >= 8, let bytes = read(pointer &+ 8, length - 8) else { throw Failure.invalid }
        return bytes
    }

    /// Runs one export, dropping the references it left behind afterwards.
    private func call<Decoded>(_ name: String, _ arguments: [Int32], read: (inout PostcardReader) throws -> Decoded) throws -> Decoded {
        defer { host.reset() }
        let bytes = try result(try invoke(name, arguments))
        var reader = PostcardReader(bytes)
        do {
            return try read(&reader)
        } catch {
            throw Failure.invalid
        }
    }

    private func encoded(_ write: (inout PostcardWriter) -> Void) -> Int32 {
        var writer = PostcardWriter()
        write(&writer)
        return host.store(.bytes(writer.bytes))
    }

    // MARK: - The source's calls

    func search(query: String?, page: Int, filters: [AidokuFilterValue]) throws -> AidokuMangaPage {
        let queryID = query.map { host.store($0) } ?? -1
        let filtersID = encoded { writer in writer.list(filters) { $1.encode(into: &$0) } }
        return try call("get_search_manga_list", [queryID, Int32(clamping: page), filtersID]) { try AidokuMangaPage.decode(&$0) }
    }

    /// The source's home page, when it has one (`get_home`).
    func home() throws -> [AidokuHomeSection]? {
        guard exports.contains("get_home") else { return nil }
        return try call("get_home", []) { try AidokuHome.decode(&$0) }
    }

    func list(_ listing: AidokuListing, page: Int) throws -> AidokuMangaPage {
        guard exports.contains("get_manga_list") else { throw Failure.unsupported("get_manga_list") }
        let listingID = encoded { listing.encode(into: &$0) }
        return try call("get_manga_list", [listingID, Int32(clamping: page)]) { try AidokuMangaPage.decode(&$0) }
    }

    func update(_ manga: AidokuTitle, details: Bool, chapters: Bool) throws -> AidokuTitle {
        let mangaID = encoded { manga.encode(into: &$0) }
        return try call("get_manga_update", [mangaID, details ? 1 : 0, chapters ? 1 : 0]) { try AidokuTitle.decode(&$0) }
    }

    func pages(_ manga: AidokuTitle, _ chapter: AidokuChapter) throws -> [AidokuPage] {
        let mangaID = encoded { manga.encode(into: &$0) }
        let chapterID = encoded { chapter.encode(into: &$0) }
        return try call("get_page_list", [mangaID, chapterID]) { try $0.list { try AidokuPage.decode(&$0) } }
    }

    /// Listings the source makes at run time, when it has them.
    func dynamicListings() -> [AidokuListing]? {
        guard exports.contains("get_listings") else { return nil }
        return try? call("get_listings", []) { reader in
            try reader.list { item in
                AidokuListing(id: try item.string(), name: try item.string(), kind: Int(try item.varint()))
            }
        }
    }

    /// The request for an image, with the headers the source wants; nil when it has no opinion.
    func imageRequest(url: String, context: [String: String]?) throws -> URLRequest? {
        guard exports.contains("get_image_request") else { return nil }
        defer { host.reset() }
        let urlID = encoded { $0.string(url) }
        let contextID = context.map { context in encoded { $0.map(context) } } ?? -1
        var reader = PostcardReader(try result(try invoke("get_image_request", [urlID, contextID])))
        guard let request = host.request(try reader.int()), let address = request.url else { return nil }
        var urlRequest = URLRequest(url: address)
        urlRequest.httpMethod = request.method
        for (name, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: name) }
        if urlRequest.value(forHTTPHeaderField: "User-Agent") == nil {
            urlRequest.setValue(host.userAgent, forHTTPHeaderField: "User-Agent")
        }
        return urlRequest
    }

    /// The page image as the source puts it back together (`process_page_image`), as PNG data; nil
    /// when the source doesn't process its pages or the image isn't one it can read.
    func processedPage(_ data: Data, status: Int, headers: [String: String], request: URLRequest, context: [String: String]?) throws -> Data? {
        guard exports.contains("process_page_image") else { return nil }
        defer { host.reset() }
        guard let image = AidokuCanvas.image(from: Array(data)) else { return nil }
        let imageID = host.store(.image(image))
        let responseID = encoded { writer in
            writer.varint(UInt64(max(0, min(status, Int(UInt16.max)))))
            writer.map(headers)
            writer.optional(request.url?.absoluteString) { $0.string($1) }
            writer.map(request.allHTTPHeaderFields ?? [:])
            writer.int(imageID)
        }
        let contextID = context.map { context in encoded { $0.map(context) } } ?? -1
        var reader = PostcardReader(try result(try invoke("process_page_image", [responseID, contextID])))
        guard case let .image(processed)? = host.item(try reader.int()) else { return nil }
        return AidokuCanvas.png(processed)
    }

    /// The key of the title a link on the source's site opens (`handle_deep_link`), if it is one.
    func deepLink(_ url: String) throws -> String? {
        guard exports.contains("handle_deep_link") else { return nil }
        defer { host.reset() }
        let urlID = encoded { $0.string(url) }
        var reader = PostcardReader(try result(try invoke("handle_deep_link", [urlID])))
        let found = try reader.optional { try $0.optional { try $0.string() } }
        return found ?? nil
    }
}
