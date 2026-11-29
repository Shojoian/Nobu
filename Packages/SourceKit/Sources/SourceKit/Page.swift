import Foundation

/// One page of a chapter.
public struct Page: Hashable, Sendable {
    /// Given by the source: it orders pages, but need not start at 0 or be dense.
    public var index: Int32
    public var content: PageContent
    public var hasDescription: Bool
    public var description: String?
    /// Sent with the page's image request.
    public var headers: [String: String]?

    public init(
        index: Int32,
        content: PageContent,
        hasDescription: Bool = false,
        description: String? = nil,
        headers: [String: String]? = nil
    ) {
        self.index = index
        self.content = content
        self.hasDescription = hasDescription
        self.description = description
        self.headers = headers
    }
}

public enum PageContent: Hashable, Sendable {
    /// The address of an image.
    case url(String)
    case text(String)
}
