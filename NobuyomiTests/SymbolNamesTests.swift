import Foundation
import Testing
import UIKit

/// Every symbol the app names by hand has to exist on the system, or it shows as an empty square
/// (as many of 0.9.0's icons did). This reads the app's code, takes the names written next to
/// `systemName:`, `systemImage:` and the like, and asks the system for each one.
struct SymbolNamesTests {
    @Test func everySymbolTheAppNamesExists() throws {
        let names = try symbolNames()
        #expect(names.count > 150, "Found only \(names.count) symbol names; the scan may have broken")
        let missing = names.filter { UIImage(systemName: $0) == nil }.sorted()
        #expect(missing.isEmpty, "Symbols that don't exist: \(missing.joined(separator: ", "))")
    }

    @Test func settingsIconsAreDistinct() throws {
        let source = try String(contentsOf: root.appendingPathComponent("Nobuyomi/Views/Settings/SettingsView.swift"), encoding: .utf8)
        let pattern = try NSRegularExpression(pattern: #"NobuSettingsLabel\(title: "[^"]+", systemImage: "([^"]+)""#)
        let symbols = pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap {
            Range($0.range(at: 1), in: source).map { String(source[$0]) }
        }
        #expect(symbols.count >= 10)
        #expect(Set(symbols).count == symbols.count, "Two More rows share an icon: \(symbols)")
    }

    // MARK: - Reading the code

    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Lines that name a symbol, and the lowercase dotted words in quotes on them.
    private func symbolNames() throws -> Set<String> {
        let marker = try NSRegularExpression(pattern: #"systemName|systemImage|[Ss]ymbol|NobuPillIcon|NobuIconTile|selectionButton\("#)
        let literal = try NSRegularExpression(pattern: #""([a-z0-9]+(?:\.[a-z0-9]+)*)""#)
        var names = Set<String>()
        let folder = root.appendingPathComponent("Nobuyomi")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        while let file = files?.nextObject() as? URL {
            guard file.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("//") else { continue }
                let range = NSRange(line.startIndex..., in: line)
                guard marker.firstMatch(in: line, range: range) != nil else { continue }
                for match in literal.matches(in: line, range: range) {
                    if let name = Range(match.range(at: 1), in: line) { names.insert(String(line[name])) }
                }
            }
        }
        return names
    }
}
