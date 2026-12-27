import Foundation
import Testing
@testable import Nobuyomi

@Suite("Downloads Live Activity")
@MainActor
struct DownloadActivityTests {
    private func job(_ id: String, progress: Double = 0, failed: Bool = false, video: Bool = false) -> DownloadActivityStatus.Job {
        .init(id: id, title: "Title \(id)", item: "Item \(id)", isVideo: video, progress: progress, failed: failed)
    }

    @Test func showsTheOneDownloadingAndTheWholeQueue() {
        let status = DownloadActivityStatus.make(
            jobs: [job("a", progress: 0.5, video: true), job("b"), job("c")],
            done: 1, failed: 0, isPaused: false, isWaitingForNetwork: false
        )
        #expect(status.phase == .downloading)
        #expect(status.title == "Title a")
        #expect(status.item == "Item a")
        #expect(status.isVideo)
        #expect(status.position == 2)
        #expect(status.total == 4)
        #expect(abs(status.progress - 1.5 / 4) < 0.0001)
    }

    @Test func aVideoOfUnknownLengthKeepsTheProgressANumber() {
        let status = DownloadActivityStatus.make(
            jobs: [job("a", progress: .nan, video: true), job("b", progress: .infinity)],
            done: 1, failed: 0, isPaused: false, isWaitingForNetwork: false
        )
        #expect(status.progress.isFinite)
    }

    @Test func theOneWithProgressComesBeforeTheTopOfTheQueue() {
        let status = DownloadActivityStatus.make(
            jobs: [job("a"), job("b", progress: 0.2)],
            done: 0, failed: 0, isPaused: false, isWaitingForNetwork: false
        )
        #expect(status.title == "Title b")
    }

    @Test func failedOnesAreLeftOutOfWhatIsLeft() {
        let status = DownloadActivityStatus.make(
            jobs: [job("a", failed: true), job("b", progress: 0.1)],
            done: 0, failed: 1, isPaused: false, isWaitingForNetwork: false
        )
        #expect(status.left == 1)
        #expect(status.failed == 1)
        #expect(status.title == "Title b")
    }

    @Test func pausedAndWaitingForANetworkShowAsSuch() {
        let jobs = [job("a", progress: 0.3)]
        #expect(DownloadActivityStatus.make(jobs: jobs, done: 0, failed: 0, isPaused: true, isWaitingForNetwork: false).phase == .paused)
        #expect(DownloadActivityStatus.make(jobs: jobs, done: 0, failed: 0, isPaused: false, isWaitingForNetwork: true).phase == .waitingForNetwork)
    }

    @Test func anEmptyQueueIsFinished() {
        let status = DownloadActivityStatus.make(
            jobs: [job("a", failed: true)],
            done: 3, failed: 1, isPaused: false, isWaitingForNetwork: false
        )
        #expect(status.phase == .finished)
        #expect(status.done == 3)
        #expect(status.failed == 1)
        #expect(status.progress == 1)
    }

    @Test func progressNeverGoesPastTheEnd() {
        let status = DownloadActivityStatus.make(
            jobs: [job("a", progress: 1.7)],
            done: 0, failed: 0, isPaused: false, isWaitingForNetwork: false
        )
        #expect(status.progress <= 1)
    }

    @Test func onlyTheLiveActivitysAddressOpensDownloads() {
        #expect(!DownloadActivity.open(URL(string: "nobu://repo?url=example")!))
        #expect(DownloadActivity.open(URL(string: "nobu://downloads")!))
        #expect(DownloadsLink.shared.isPending)
        DownloadsLink.shared.isPending = false
        QuickActions.shared.pending = nil
    }

    @Test func theAppHoldsItsWidgetExtension() {
        #expect(DownloadActivity.hasWidgetExtension)
    }

    @Test func aRefusalSaysIOSsReason() {
        let problem = DownloadActivity.Problem.refused("unsupportedTarget")
        #expect(problem.message.contains("unsupportedTarget"))
        #expect(problem.logText.contains("unsupportedTarget"))
        #expect(DownloadActivity.Problem.noWidgetExtension.logText.contains("KuraWidgets.appex"))
    }
}
