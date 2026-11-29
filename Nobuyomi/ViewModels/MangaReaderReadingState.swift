import Foundation
import SourceKit

/// Values the reader derives from its published state, and pure helpers that build that state.
extension MangaReaderViewModel {
    /// Most chapters kept loaded in continuous mode; chapters far from the reader are dropped.
    static let maximumLoadedSegments = 4

    /// The series' own mode, or the one chosen in Settings when it has none.
    var defaultViewer: Manga.Viewer {
        if let viewer = entry.manga?.viewer, viewer != .Default { return viewer }
        return PlaybackPreferences.shared.viewer(forGenres: entry.manga?.tags ?? [])
    }

    var activeViewer: Manga.Viewer {
        overrideViewer == .Default ? defaultViewer : overrideViewer
    }

    var isPaged: Bool {
        Self.isPagedViewer(activeViewer)
    }

    /// What follows the last loaded chapter; the end when none is loaded.
    var nextBoundaryForLastSegment: ReaderChapterBoundary<Manga.Chapter> {
        guard let last = segments.last else { return .end }
        return boundaryAfter(last.chapter)
    }

    var previousBoundaryForFirstSegment: ReaderChapterBoundary<Manga.Chapter> {
        guard let first = segments.first else { return .end }
        return boundaryBefore(first.chapter)
    }

    var nextChapterForLastSegment: Manga.Chapter? {
        nextBoundaryForLastSegment.chapter
    }

    var previousChapterForFirstSegment: Manga.Chapter? {
        previousBoundaryForFirstSegment.chapter
    }

    /// The current page within its chapter and that chapter's page count, as paged mode counts.
    var continuousChapterPage: (index: Int, count: Int) {
        guard flatPages.indices.contains(continuousPageIndex) else { return (0, 0) }
        let page = flatPages[continuousPageIndex]
        let count = segments.indices.contains(page.segmentIndex)
            ? segments[page.segmentIndex].pages.count
            : 0
        return (page.chapterPosition, count)
    }

    static func isPagedViewer(_ viewer: Manga.Viewer) -> Bool {
        switch viewer {
        case .Ltr, .Rtl, .Default:
            return true
        case .Vertical, .Webtoon:
            return false
        }
    }

    /// Every page of `segments` in reading order, with each page's index by ID.
    static func flatten(_ segments: [ChapterSegment]) -> (pages: [FlatPage], indexByID: [String: Int]) {
        var pages: [FlatPage] = []
        var indexByID: [String: Int] = [:]
        for (segmentIndex, segment) in segments.enumerated() {
            for (position, page) in segment.pages.enumerated() {
                let id = FlatPage.id(chapterKey: segment.chapter.key, position: position)
                indexByID[id] = pages.count
                pages.append(
                    FlatPage(
                        id: id,
                        segmentIndex: segmentIndex,
                        chapter: segment.chapter,
                        page: page,
                        globalIndex: pages.count,
                        chapterPosition: position
                    )
                )
            }
        }
        return (pages, indexByID)
    }

    /// The image requests of `pages`, as the image session identifies them.
    static func imageKeys(of pages: [Page]) -> Set<ReaderPageImageKey> {
        Set(pages.compactMap { page in
            guard case .url(let value) = page.content, let url = URL(string: value) else { return nil }
            return ReaderPageImageKey(
                request: NukeMangaReaderImagePrefetcher.urlRequest(url: url, headers: page.headers)
            )
        })
    }
}
