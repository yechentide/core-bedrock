//
// Created by yechentide on 2026/12/25
//

import CoreBedrock
import Foundation
import Testing

struct ActorCleanupTargetsTests {
    @Test(arguments: [false, true])
    func matchesSelectedActorsAndRewritesEveryDigest(includesTridents: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let db = fixture.database
        let actorTypes = ["item", "xp_orb", "arrow", "thrown_trident", "villager_v2", "xp_orb"]
        for (index, type) in actorTypes.enumerated() { try fixture.putActor(index + 1, type: "minecraft:\(type)") }
        try fixture.putActor(7, type: "addon:arrow")
        try db.putData(Data([10, 0, 0, 9]), forKey: Self.actor(8))
        let first = Self.digest(dimension: 0)
        let second = Self.digest(dimension: 42)
        let emptyAfterCleanup = Self.digest(dimension: 1)
        let firstValue = Self.ids([1, 2, 3, 4, 5, 7, 8, 9, 9])
        let secondValue = Self.ids([4, 2, 5, 3])
        try db.putData(firstValue, forKey: first)
        try db.putData(secondValue, forKey: second)
        try db.putData(Self.ids([1, 9]), forKey: emptyAfterCleanup)
        let targets: ActorCleanupTargets = [.unreferenced, .experienceOrbs, .droppedItems, .projectiles,
                                            .danglingReferences]
        let preview = try await db.cleanUpActors(targets: targets, includeThrownTridents: includesTridents,
                                                 dryRun: true)
        #expect(try db.data(forKey: first) == firstValue)
        #expect(try db.data(forKey: second) == secondValue)
        #expect(db.containsKey(Self.actor(3)))
        #expect(preview.unreferenced == 1)
        #expect(preview.experienceOrbs == 2)
        #expect(preview.droppedItems == 1)
        #expect(preview.projectiles == (includesTridents ? 2 : 1))
        #expect(preview.uniqueActors == (includesTridents ? 5 : 4))
        #expect(preview.danglingReferences == 3)
        #expect(preview.updatedDigests == 3)
        #expect(preview.deletedDigests == 0)
        #expect(preview.unreadableActors == 1)
        let result = try await db.cleanUpActors(targets: targets, includeThrownTridents: includesTridents,
                                                dryRun: false)
        #expect(result.uniqueActors == preview.uniqueActors)
        #expect(result.danglingReferences == preview.danglingReferences)
        #expect(result.updatedDigests == preview.updatedDigests)
        #expect(result.deletedDigests == 0)
        #expect(try db.data(forKey: first) == Self.ids(includesTridents ? [5, 7, 8] : [4, 5, 7, 8]))
        #expect(try db.data(forKey: second) == Self.ids(includesTridents ? [5] : [4, 5]))
        #expect(try db.data(forKey: emptyAfterCleanup).isEmpty)
        #expect(db.containsKey(Self.actor(4)) == !includesTridents)
        for id in [1, 2, 3, 6] { #expect(!db.containsKey(Self.actor(id))) }
        for id in [5, 7, 8] { #expect(db.containsKey(Self.actor(id))) }
    }

    @Test func projectileCleanupLeavesTridentsAndDoesNotRepairMissingActorsByDefault() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        try fixture.putActor(1, type: "minecraft:snowball")
        try fixture.putActor(2, type: "minecraft:thrown_trident")
        let nested = try CompoundTag(name: "Item", [StringTag(name: "id", "minecraft:arrow")])
        let actor = try CompoundTag(name: "", [nested, StringTag(name: "identifier", "minecraft:villager_v2")])
        try fixture.database.putData(actor.toData(), forKey: Self.actor(3))
        let key = Self.digest(dimension: 0)
        try fixture.database.putData(Self.ids([9, 1, 2, 3]), forKey: key)
        let report = try await fixture.database.cleanUpActors(targets: .projectiles, dryRun: false)
        #expect(report.projectiles == 1)
        #expect(report.danglingReferences == 0)
        #expect(try fixture.database.data(forKey: key) == Self.ids([9, 2, 3]))
        #expect(!fixture.database.containsKey(Self.actor(1)))
        #expect(fixture.database.containsKey(Self.actor(2)))
        #expect(fixture.database.containsKey(Self.actor(3)))
    }

    @Test func repairOnlyPreservesActorsAndRemovesOnlyMissingEntries() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        try fixture.putActor(1, type: "minecraft:item")
        try fixture.putActor(2, type: "minecraft:arrow")
        let key = Self.digest(dimension: 0)
        try fixture.database.putData(Self.ids([9, 1, 9, 1, 8]), forKey: key)
        let report = try await fixture.database.cleanUpActors(targets: .danglingReferences, dryRun: false)
        #expect(report.danglingReferences == 3)
        #expect(report.updatedDigests == 1)
        #expect(report.deletedDigests == 0)
        #expect(report.uniqueActors == 0)
        #expect(try fixture.database.data(forKey: key) == Self.ids([1, 1]))
        #expect(fixture.database.containsKey(Self.actor(1)))
        #expect(fixture.database.containsKey(Self.actor(2)))
    }

    @Test func deletesOnlyEmptyDigestsWhenSelectedAlone() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let db = fixture.database
        let empty = Self.digest(dimension: 42)
        let dangling = Self.digest(dimension: 0)
        try db.putData(Data(), forKey: empty)
        try db.putData(Self.ids([9]), forKey: dangling)
        let preview = try await db.cleanUpActors(targets: .emptyDigests, dryRun: true)
        #expect(preview.hasChanges)
        #expect(preview.deletedDigests == 1)
        #expect(db.containsKey(empty))
        let result = try await db.cleanUpActors(targets: .emptyDigests, dryRun: false)
        #expect(result.deletedDigests == 1)
        #expect(result.updatedDigests == 0)
        #expect(result.uniqueActors == 0)
        #expect(!db.containsKey(empty))
        #expect(try db.data(forKey: dangling) == Self.ids([9]))
        #expect(try await !db.cleanUpActors(targets: .emptyDigests, dryRun: true).hasChanges)
    }

    @Test func countsEmptiedDigestsAsDeletionsNotUpdates() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let db = fixture.database
        try fixture.putActor(1, type: "minecraft:item")
        try fixture.putActor(2, type: "minecraft:villager_v2")
        let mixed = Self.digest(dimension: 0)
        let emptiedByActorDeletion = Self.digest(dimension: 1)
        let emptiedByRepair = Self.digest(dimension: 2)
        try db.putData(Self.ids([1, 2]), forKey: mixed)
        try db.putData(Self.ids([1]), forKey: emptiedByActorDeletion)
        try db.putData(Self.ids([9]), forKey: emptiedByRepair)
        let targets: ActorCleanupTargets = [.droppedItems, .danglingReferences, .emptyDigests]
        for dryRun in [true, false] {
            let report = try await db.cleanUpActors(targets: targets, dryRun: dryRun)
            #expect(report.updatedDigests == 1)
            #expect(report.deletedDigests == 2)
            #expect(report.danglingReferences == 1)
            #expect(report.uniqueActors == 1)
            #expect(db.containsKey(emptiedByActorDeletion) == dryRun)
            #expect(db.containsKey(emptiedByRepair) == dryRun)
            #expect(try db.data(forKey: mixed) == Self.ids(dryRun ? [1, 2] : [2]))
        }
    }

    @Test func malformedDigestAbortsBeforeChangingAnyRecords() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        try fixture.putActor(1, type: "minecraft:item")
        let valid = Self.digest(dimension: 0)
        let malformed = Self.digest(dimension: 1)
        try fixture.database.putData(Self.ids([1, 9]), forKey: valid)
        try fixture.database.putData(Data([1]), forKey: malformed)
        await #expect(throws: LvDBError.self) {
            let targets: ActorCleanupTargets = [.droppedItems, .danglingReferences, .emptyDigests]
            _ = try await fixture.database.cleanUpActors(targets: targets, dryRun: false)
        }
        #expect(try fixture.database.data(forKey: valid) == Self.ids([1, 9]))
        #expect(fixture.database.containsKey(Self.actor(1)))
    }

    private static func ids(_ values: [Int]) -> Data {
        Data(values.flatMap { withUnsafeBytes(of: UInt64($0).littleEndian, Array.init) })
    }

    private static func actor(_ id: Int) -> Data { Data("actorprefix".utf8) + Self.ids([id]) }

    private static func digest(dimension: UInt8) -> Data {
        let key = Data("digp".utf8) + Self.ids([0])
        return dimension == 0 ? key : key + Data([dimension, 0, 0, 0])
    }

    private struct Fixture {
        let directory: URL
        let database: LevelDB

        init() throws {
            self.directory = URL.temporaryDirectory.appending(path: "actor-cleanup-tests-\(UUID())")
            self.database = try LevelDB(dbPath: self.directory.path(percentEncoded: false), createIfMissing: true)
        }

        func putActor(_ id: Int, type: String) throws {
            let tag = try CompoundTag(name: "", [StringTag(name: "identifier", type)])
            try self.database.putData(tag.toData(), forKey: ActorCleanupTargetsTests.actor(id))
        }

        func close() {
            self.database.close()
            try? FileManager.default.removeItem(at: self.directory)
        }
    }
}
