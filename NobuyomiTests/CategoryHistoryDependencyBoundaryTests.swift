import XCTest
@testable import Nobuyomi

final class CategoryHistoryDependencyBoundaryTests: XCTestCase {
    func testMigratedViewsAndViewModelsHaveNoDirectGlobalsOrManagerOwnership() throws {
        let paths = [
            "Nobuyomi/Views/Library/CategoryAssignmentSheet.swift",
            "Nobuyomi/Views/Library/CategorySettingsView.swift",
            "Nobuyomi/Views/Library/HistoryView.swift",
            "Nobuyomi/ViewModels/CategoryAssignmentViewModel.swift",
            "Nobuyomi/ViewModels/CategorySettingsViewModel.swift",
            "Nobuyomi/ViewModels/HistoryViewModel.swift"
        ]
        let forbidden = [
            "@EnvironmentObject",
            "LibraryManager.shared",
            "HistoryManager.shared",
            "AppDatabase.shared",
            "SnackBarManager.shared",
            "AppLogger",
            "UserDefaults.standard",
            "URLSession.shared",
            "FileManager.default",
            "UIApplication.shared",
            "AnyView",
            ".configure("
        ]

        for path in paths {
            let source = try sourceFile(path)
            for token in forbidden {
                XCTAssertFalse(source.contains(token), "\(path) contains forbidden \(token)")
            }
        }
    }

    func testScreensOwnInjectedViewModelsWithStateObject() throws {
        let assignment = try sourceFile("Nobuyomi/Views/Library/CategoryAssignmentSheet.swift")
        let settings = try sourceFile("Nobuyomi/Views/Library/CategorySettingsView.swift")
        let history = try sourceFile("Nobuyomi/Views/Library/HistoryView.swift")

        XCTAssertTrue(assignment.contains("@StateObject private var viewModel: CategoryAssignmentViewModel"))
        XCTAssertTrue(assignment.contains("init(viewModel: @autoclosure @escaping () -> CategoryAssignmentViewModel)"))
        XCTAssertTrue(settings.contains("@StateObject private var viewModel: CategorySettingsViewModel"))
        XCTAssertTrue(settings.contains("init(viewModel: @autoclosure @escaping () -> CategorySettingsViewModel)"))
        XCTAssertTrue(history.contains("@StateObject private var viewModel: HistoryViewModel"))
    }

    func testEveryCategoryAndHistoryConstructionSiteUsesFactoryComposition() throws {
        let library = try sourceFile("Nobuyomi/Views/Library/LibraryView.swift")
        let mediaDetail = try sourceFile("Nobuyomi/Views/Browse/MediaDetailView.swift")
        let snackBar = try sourceFile("Nobuyomi/Views/Shared/SnackBarOverlay.swift")
        let appFactory = try sourceFile("Nobuyomi/Views/Search/SearchRouteFactory.swift")
        let focusedFactory = try sourceFile("Nobuyomi/Views/Library/CategoryHistoryViewFactory.swift")

        XCTAssertTrue(library.contains("viewFactory.makeCategoryAssignmentSheet(itemID: intent.id)"))
        XCTAssertTrue(library.contains("viewFactory.makeCategorySettingsView()"))
        XCTAssertTrue(library.contains("viewFactory.makeHistoryView()"))
        XCTAssertTrue(mediaDetail.contains("categoryHistoryViewFactory.makeCategoryAssignmentSheet(itemID: intent.itemID)"))
        XCTAssertTrue(snackBar.contains("categoryHistoryViewFactory.makeCategoryAssignmentSheet(itemID: wrapper.id)"))
        XCTAssertFalse(snackBar.contains("SnackBarManager"))
        XCTAssertTrue(snackBar.contains("messageCenter.dismiss(messageID: toast.id)"))
        XCTAssertTrue(appFactory.contains("let categoryHistoryViewFactory: CategoryHistoryViewFactory"))
        XCTAssertTrue(focusedFactory.contains("CategoryAssignmentSheet(viewModel:"))
        XCTAssertTrue(focusedFactory.contains("CategorySettingsView(viewModel:"))
        XCTAssertTrue(focusedFactory.contains("HistoryView(viewModel:"))

        let allSwift = try allProductionSwiftSource()
        XCTAssertEqual(occurrences(of: "CategoryAssignmentSheet(viewModel:", in: allSwift), 1)
        XCTAssertEqual(occurrences(of: "CategorySettingsView(viewModel:", in: allSwift), 1)
        XCTAssertEqual(occurrences(of: "HistoryView(viewModel:", in: allSwift), 1)
    }

    func testDurableAPIsAreNarrowAndViewsDoNotIssuePersistenceCalls() throws {
        let libraryManager = try sourceFile("Nobuyomi/Managers/LibraryManager.swift")
        let historyManager = try sourceFile("Nobuyomi/Managers/HistoryManager.swift")
        let views = try [
            "Nobuyomi/Views/Library/CategoryAssignmentSheet.swift",
            "Nobuyomi/Views/Library/CategorySettingsView.swift",
            "Nobuyomi/Views/Library/HistoryView.swift"
        ].map(sourceFile).joined(separator: "\n")

        for signature in [
            "deleteCategoryDurably(id: String) async throws",
            "toggleCategoryDurably(forItemID itemID: String, categoryID: String) async throws",
            "reorderCategoriesDurably(userCategoryIDs: [String]) async throws",
            "createCategoryAndAssignDurably(name: String, itemID: String) async throws -> String"
        ] {
            XCTAssertTrue(libraryManager.contains(signature), "Missing \(signature)")
        }
        XCTAssertTrue(libraryManager.contains("public func renameCategory(id: String, to name: String) async throws"))
        XCTAssertTrue(historyManager.contains("clearHistoryDurably() async throws"))
        XCTAssertFalse(views.contains("dbPool"))
        XCTAssertFalse(views.contains("createCategory(name:"))
        XCTAssertFalse(views.contains("renameCategory(id:"))
        XCTAssertFalse(views.contains("deleteCategoryDurably"))
        XCTAssertFalse(views.contains("toggleCategoryDurably"))
        XCTAssertFalse(views.contains("removeChapterDurably"))
        XCTAssertFalse(views.contains("removeSeriesDurably"))
        XCTAssertFalse(views.contains("clearHistoryDurably"))
    }

    private func sourceFile(_ path: String) throws -> String {
        try String(contentsOf: repositoryRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private func allProductionSwiftSource() throws -> String {
        let root = repositoryRoot.appendingPathComponent("Nobuyomi")
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var sources: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            sources.append(try String(contentsOf: url, encoding: .utf8))
        }
        return sources.joined(separator: "\n")
    }

    private func occurrences(of needle: String, in haystack: String) -> Int {
        haystack.components(separatedBy: needle).count - 1
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
