import SourceKit
import SwiftUI

/// A title to pick up again: its cover, wide, and where reading or watching stopped.
struct ContinueCard: View {
    let record: HistoryRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            CoverImage(url: record.entry.thumbnailUrl, source: record.source, entryURL: record.entry.url)
                .frame(width: 244, height: 137)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: record.source.kind == .anime ? "play.fill" : "book.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(.black.opacity(0.55), in: Circle())
                        .padding(10)
                }
                .padding(.bottom, 6)
            Text(record.entry.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(verbatim: detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 244, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// The chapter or episode, and for an episode the time it stopped at.
    private var detail: String {
        guard record.source.kind == .anime,
              let seconds = ExtensionReadState.position(record.source, record.entry.url, record.item),
              seconds > 0 else { return record.item.name }
        return "\(record.item.name) · \(Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond)))"
    }
}
