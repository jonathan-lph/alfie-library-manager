import Foundation
import SwiftData
import Testing
@testable import MediaCatalogueKit

/// A store that cannot be read or saved says so, and refuses writes that depend on a failed read.
@MainActor
@Suite struct StoreFailureTests {
    static let saveFailed = CatalogueError.saveFailed("simulated failure")
    static let readFailed = CatalogueError.readFailed("simulated failure")

    @Test func aFailedSaveIsReported() throws {
        let catalogue = try TestCatalogue()
        catalogue.faults.failsSaves = true

        catalogue.addItem("Alpha")

        #expect(catalogue.errors.list == [Self.saveFailed])
    }

    @Test func aSuccessfulSaveReportsNothing() throws {
        let catalogue = try TestCatalogue()
        catalogue.addItem("Alpha")
        _ = try catalogue.store.createTag(named: "Chill")
        #expect(catalogue.errors.list.isEmpty)
    }

    @Test func queueServiceSavesThroughTheStore() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let queue = QueueService(store: catalogue.store)
        queue.enqueue(items: [alpha])
        catalogue.faults.failsSaves = true

        queue.currentItemID = alpha.id
        queue.setResumePosition(12, for: alpha.id)

        #expect(catalogue.errors.list == [Self.saveFailed, Self.saveFailed])
    }

    @Test func aFailedReadIsReportedAndListsNothing() throws {
        let catalogue = try TestCatalogue()
        catalogue.addItem("Alpha")
        catalogue.faults.failsReads = true

        #expect(catalogue.store.items().isEmpty)
        #expect(catalogue.errors.list == [Self.readFailed])
    }

    @Test func repeatedFailedReadsAreReportedOnceUntilAReadSucceeds() throws {
        let catalogue = try TestCatalogue()
        catalogue.faults.failsReads = true
        _ = catalogue.store.items()
        _ = catalogue.store.tags()
        #expect(catalogue.errors.list.count == 1)

        catalogue.faults.failsReads = false
        _ = catalogue.store.items()
        catalogue.faults.failsReads = true
        _ = catalogue.store.items()
        #expect(catalogue.errors.list.count == 2)
    }

    @Test func aFailedReadCreatesNoSecondQueue() throws {
        let catalogue = try TestCatalogue()
        let alpha = catalogue.addItem("Alpha")
        let original = catalogue.store.queue()
        catalogue.faults.failsReads = true

        let detached = catalogue.store.queue()
        let result = catalogue.store.add([alpha], to: detached)
        let inserted = catalogue.store.insert(alpha, after: nil, in: detached)
        catalogue.faults.failsReads = false

        #expect(detached.id != original.id)
        #expect(result.added.isEmpty)
        #expect(!inserted)
        #expect(catalogue.errors.list == [Self.readFailed])
        let queues = try catalogue.container.mainContext.fetch(FetchDescriptor<Playlist>()).filter(\.isQueue)
        #expect(queues.map(\.id) == [original.id])
    }

    @Test func aFailedReadCreatesNoDuplicateTag() throws {
        let catalogue = try TestCatalogue()
        _ = try catalogue.store.createTag(named: "Chill")
        catalogue.faults.failsReads = true

        #expect(throws: Self.readFailed) { try catalogue.store.createTag(named: "chill") }

        catalogue.faults.failsReads = false
        #expect(catalogue.store.tags().map(\.name) == ["Chill"])
    }

    @Test func aFailedReadRefusesRenamingOrMovingTags() throws {
        let catalogue = try TestCatalogue()
        let mood = try catalogue.store.createCategory(named: "Mood")
        let chill = try catalogue.store.createTag(named: "Chill")
        catalogue.faults.failsReads = true

        #expect(throws: Self.readFailed) { try catalogue.store.rename(chill, to: "Calm") }
        #expect(throws: Self.readFailed) { try catalogue.store.move(chill, to: mood) }
        #expect(throws: Self.readFailed) { try catalogue.store.move([chill], to: mood) }
        #expect(chill.name == "Chill")
        #expect(chill.category == nil)
    }

    @Test func aFailedReadCreatesNoDuplicateCategory() throws {
        let catalogue = try TestCatalogue()
        let mood = try catalogue.store.createCategory(named: "Mood")
        let genre = try catalogue.store.createCategory(named: "Genre")
        catalogue.faults.failsReads = true

        #expect(throws: Self.readFailed) { try catalogue.store.createCategory(named: "Mood") }
        #expect(throws: Self.readFailed) { try catalogue.store.rename(genre, to: "Mood") }

        catalogue.faults.failsReads = false
        #expect(catalogue.store.categories().map(\.name) == [mood.name, "Genre"])
    }

    @Test func aFailedReadTreatsAPathAsTakenSoImportAddsNoDuplicate() throws {
        let catalogue = try TestCatalogue()
        catalogue.faults.failsReads = true

        #expect(catalogue.store.containsItem(atPath: "/media/New.mp3"))
        #expect(catalogue.errors.list == [Self.readFailed])
    }
}
