import Foundation
import SourceKit
import ZIPFoundation

/// Files the person put on the device, as sources: `Local Manga/<Series>/<chapter folder, .cbz, .zip, .cbr,
/// .rar, .cb7, .7z, .cbt, .epub or .pdf>` and `Local Anime/<Series>/<episode>.mp4` in the app's folder in Files. A series' `cover` image, or
/// its first one, is its cover. Addresses are paths below the folder, so they survive reinstalls.
nonisolated enum LocalLibrary {
    static let manga = ExtensionSource(
        id: "local.manga", name: String(localized: "Local Manga"), lang: "all", kind: .manga,
        packageName: "", supportsLatest: false, baseUrl: nil, headers: nil
    )
    static let anime = ExtensionSource(
        id: "local.anime", name: String(localized: "Local Anime"), lang: "all", kind: .anime,
        packageName: "", supportsLatest: false, baseUrl: nil, headers: nil
    )

    static var sources: [ExtensionSource] { [anime, manga] }

    private static let imageTypes: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "avif", "heic"]
    private static let zipTypes: Set<String> = ["cbz", "zip"]
    private static let archiveTypes = zipTypes.union(SystemArchive.types)
    private static let bookTypes: Set<String> = [LocalBooks.epubType, LocalBooks.pdfType]
    private static let videoTypes: Set<String> = ["mp4", "m4v", "mov", "mkv", "webm", "avi", "ts", "flv", "wmv"]
    private static let subtitleTypes = ["vtt", "srt", "ass", "ssa"]

    static func root(_ kind: ExtensionKind) -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(kind == .anime ? "Local Anime" : "Local Manga", isDirectory: true)
    }

    /// Makes the folders, so they show in Files.
    static func prepare() {
        for kind in [ExtensionKind.manga, .anime] {
            try? FileManager.default.createDirectory(at: root(kind), withIntermediateDirectories: true)
        }
    }

    // MARK: - Listing

    static func browse(_ source: ExtensionSource, query: String) -> ExtensionEntriesPage {
        prepare()
        let entries = contents(of: root(source.kind))
            .filter { isDirectory($0) }
            .filter { query.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(query) }
            .map { entry(source, folder: $0) }
        return ExtensionEntriesPage(entries: entries, hasNextPage: false)
    }

    /// The series' details, with what a details.json or ComicInfo.xml in its folder (or in its first
    /// chapter) says about it.
    static func details(_ source: ExtensionSource, entry: ExtensionEntry) -> ExtensionEntry {
        let folder = root(source.kind).appendingPathComponent(entry.url, isDirectory: true)
        let plain = self.entry(source, folder: folder)
        guard source.kind == .manga else { return plain }
        let first = contents(of: folder).first { isDirectory($0) || archiveTypes.contains($0.pathExtension.lowercased()) }
        return LocalMetadata.series(plain, folder: folder, firstChapter: first)
    }

    private static func entry(_ source: ExtensionSource, folder: URL) -> ExtensionEntry {
        ExtensionEntry(
            url: folder.lastPathComponent,
            title: folder.lastPathComponent,
            thumbnailUrl: coverPath(source, folder: folder),
            author: nil, artist: nil, description: nil, genres: [], status: 0, initialized: true, memo: nil
        )
    }

    /// A path below the source's folder: an image, or an archive whose first page is the cover.
    private static func coverPath(_ source: ExtensionSource, folder: URL) -> String? {
        let files = contents(of: folder)
        let images = files.filter { imageTypes.contains($0.pathExtension.lowercased()) }
        if let cover = images.first(where: { $0.deletingPathExtension().lastPathComponent.lowercased() == "cover" }) ?? images.first {
            return folder.lastPathComponent + "/" + cover.lastPathComponent
        }
        for file in files.prefix(3) {
            if isDirectory(file), let image = contents(of: file).first(where: { imageTypes.contains($0.pathExtension.lowercased()) }) {
                return [folder.lastPathComponent, file.lastPathComponent, image.lastPathComponent].joined(separator: "/")
            }
            if archiveTypes.union(bookTypes).contains(file.pathExtension.lowercased()) {
                return folder.lastPathComponent + "/" + file.lastPathComponent
            }
        }
        return nil
    }

    static func cover(_ sourceID: String, path: String) throws -> Data {
        let file = root(sourceID == anime.id ? .anime : .manga).appendingPathComponent(path)
        let type = file.pathExtension.lowercased()
        if type == LocalBooks.pdfType { return try LocalBooks.image(page: 0, ofPDF: file) }
        if type == LocalBooks.epubType {
            guard let first = try LocalBooks.book(file).images.first else { throw CocoaError(.fileNoSuchFile) }
            return try data(of: first, in: file)
        }
        if archiveTypes.contains(type) {
            guard let first = try imageNames(in: file).first else { throw CocoaError(.fileNoSuchFile) }
            return try data(of: first, in: file)
        }
        return try Data(contentsOf: file)
    }

    static func items(_ source: ExtensionSource, entry: ExtensionEntry) -> [ExtensionItem] {
        let folder = root(source.kind).appendingPathComponent(entry.url, isDirectory: true)
        let files = contents(of: folder).filter { file in
            let type = file.pathExtension.lowercased()
            if source.kind == .anime { return videoTypes.contains(type) }
            return isDirectory(file) || archiveTypes.contains(type) || bookTypes.contains(type)
        }
        // Newest first, as sources list them.
        return files.reversed().map { file in
            let name = isDirectory(file) ? file.lastPathComponent : file.deletingPathExtension().lastPathComponent
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            // A chapter's ComicInfo.xml can name it, number it and say who translated it.
            let info = source.kind == .manga ? LocalMetadata.comicInfo(of: file) : nil
            return ExtensionItem(
                url: entry.url + "/" + file.lastPathComponent,
                name: info?["Title"] ?? name,
                number: info?["Number"].flatMap { Float($0) } ?? number(in: name),
                dateUpload: Int64(modified.timeIntervalSince1970 * 1000),
                scanlator: info?["Translator"] ?? info?["ScanInformation"], summary: nil, previewUrl: nil, filler: false, memo: nil
            )
        }
    }

    /// The last number in a name ("Chapter 12.5", "S01E03"), or -1.
    private static func number(in name: String) -> Float {
        var found: Float = -1
        var digits = ""
        for character in name + " " {
            if character.isASCII, character.isNumber || (character == "." && !digits.isEmpty && !digits.contains(".")) {
                digits.append(character)
            } else if !digits.isEmpty {
                if let value = Float(digits.hasSuffix(".") ? String(digits.dropLast()) : digits) { found = value }
                digits = ""
            }
        }
        return found
    }

    // MARK: - Reading

    static func pages(of item: ExtensionItem) -> [URL] {
        let file = root(.manga).appendingPathComponent(item.url)
        if isDirectory(file) {
            return contents(of: file)
                .filter { imageTypes.contains($0.pathExtension.lowercased()) }
                .map { ExtensionImageURL.local($0) }
        }
        func address(_ query: [URLQueryItem]) -> URL {
            var components = URLComponents()
            components.scheme = ExtensionImageURL.scheme
            components.host = "page"
            components.queryItems = query
            return components.url ?? ExtensionImageURL.local(file)
        }
        switch file.pathExtension.lowercased() {
        case LocalBooks.pdfType:
            return (0..<LocalBooks.pageCount(ofPDF: file)).map {
                address([URLQueryItem(name: "pdf", value: item.url), URLQueryItem(name: "number", value: String($0))])
            }
        case LocalBooks.epubType:
            return ((try? LocalBooks.book(file).images) ?? []).map {
                address([URLQueryItem(name: "archive", value: item.url), URLQueryItem(name: "name", value: $0)])
            }
        default:
            return ((try? imageNames(in: file)) ?? []).map {
                address([URLQueryItem(name: "archive", value: item.url), URLQueryItem(name: "name", value: $0)])
            }
        }
    }

    /// Whether a chapter is text rather than pictures: an EPUB that isn't a comic.
    static func isText(_ item: ExtensionItem) -> Bool {
        let file = root(.manga).appendingPathComponent(item.url)
        guard file.pathExtension.lowercased() == LocalBooks.epubType else { return false }
        return (try? LocalBooks.book(file).isComic) == false
    }

    static func text(of item: ExtensionItem) throws -> [String] {
        try LocalBooks.text(of: root(.manga).appendingPathComponent(item.url))
    }

    /// One page of a PDF, for the image pipeline.
    static func page(pdf path: String, number: Int) throws -> Data {
        try LocalBooks.image(page: number, ofPDF: root(.manga).appendingPathComponent(path))
    }

    /// One page of an archive, for the image pipeline.
    static func page(archive path: String, name: String) throws -> Data {
        try data(of: name, in: root(.manga).appendingPathComponent(path))
    }

    static func videos(of item: ExtensionItem) -> [Anime.Video] {
        let file = root(.anime).appendingPathComponent(item.url)
        let base = file.deletingPathExtension()
        let subtitles = subtitleTypes
            .map { base.appendingPathExtension($0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .map { Anime.Subtitle(url: $0.absoluteString, language: $0.pathExtension.uppercased(), format: $0.pathExtension) }
        return [Anime.Video(
            url: file.absoluteString,
            quality: String(localized: "On This Device"),
            subtitles: subtitles.isEmpty ? nil : subtitles
        )]
    }

    // MARK: - Files

    private static func contents(of folder: URL) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey], options: [.skipsHiddenFiles]
        )) ?? []
        return files.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private static func imageNames(in archive: URL) throws -> [String] {
        let paths: [String]
        if SystemArchive.types.contains(archive.pathExtension.lowercased()) {
            paths = try SystemArchive.names(in: archive)
        } else {
            paths = try Archive(url: archive, accessMode: .read).filter { $0.type == .file }.map(\.path)
        }
        return paths
            .filter { imageTypes.contains(URL(fileURLWithPath: $0).pathExtension.lowercased()) && !$0.hasPrefix("__MACOSX") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private static func data(of name: String, in archive: URL) throws -> Data {
        if SystemArchive.types.contains(archive.pathExtension.lowercased()) {
            return try SystemArchive.data(of: name, in: archive)
        }
        let archive = try Archive(url: archive, accessMode: .read)
        guard let entry = archive[name] else { throw CocoaError(.fileNoSuchFile) }
        var data = Data()
        _ = try archive.extract(entry) { data.append($0) }
        return data
    }
}

extension ExtensionSource {
    /// Files on the device rather than an extension.
    nonisolated var isLocal: Bool { id == LocalLibrary.manga.id || id == LocalLibrary.anime.id }
}
