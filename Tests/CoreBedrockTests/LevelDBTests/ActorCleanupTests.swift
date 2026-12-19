//
// Created by yechentide on 2026/12/19
//

@testable import CoreBedrock
import Foundation
import Testing

struct ActorCleanupTests {
    @Test
    func removesOnlyActorsUnreferencedByAnyDigest() async throws {
        let (db, path) = try Self.makeDatabase()
        defer { Self.close(db, path: path) }

        let shared = Data([0x00, 0xFF, 0x40, 0x00, 0x80, 0x01, 0x00, 0x00])
        let endOnly = Data(repeating: 2, count: 8)
        let customOnly = Data(repeating: 3, count: 8)
        let orphan = Data(repeating: 4, count: 8)
        let missing = Data(repeating: 5, count: 8)
        let actorValue = Data([0x0A, 0x00, 0x00, 0x00])
        let actorKeys = [shared, endOnly, customOnly, orphan].map(LvDBKeyFactory.makeActorKey(id:))
        for key in actorKeys {
            try db.putData(actorValue, forKey: key)
        }

        let digests = [
            (LvDBKeyFactory.makeDigpKey(x: -100, z: -200, dimension: .overworld), shared + missing),
            (LvDBKeyFactory.makeDigpKey(x: 0, z: 0, dimension: .theNether), shared),
            (LvDBKeyFactory.makeDigpKey(x: 0, z: 0, dimension: .theEnd), endOnly),
            (Data("digp".utf8) + Data(repeating: 0, count: 8) + Data([0x95, 0x35, 0x03, 0x00]), customOnly),
            (LvDBKeyFactory.makeDigpKey(x: 10, z: 10, dimension: .overworld), Data()),
        ]
        for (key, value) in digests {
            try db.putData(value, forKey: key)
        }

        let otherRecords = [Data("actorprefix-meta".utf8), Data("~local_player".utf8)]
        for key in otherRecords {
            try db.putData(actorValue, forKey: key)
        }

        #expect(try await db.removeUnreferencedActors(dryRun: true) == 1)
        #expect(try db.data(forKey: actorKeys[3]) == actorValue)
        #expect(try await db.removeUnreferencedActors() == 1)
        #expect(!db.containsKey(actorKeys[3]))
        #expect(!db.containsKey(LvDBKeyFactory.makeActorKey(id: missing)))
        for key in actorKeys.prefix(3) + otherRecords {
            #expect(try db.data(forKey: key) == actorValue)
        }
        for (key, value) in digests {
            #expect(try db.data(forKey: key) == value)
        }
        #expect(try await db.removeUnreferencedActors() == 0)
    }

    @Test(arguments: [false, true])
    func malformedDigestAbortsWithoutDeletingActors(invalidKey: Bool) async throws {
        let (db, path) = try Self.makeDatabase()
        defer { Self.close(db, path: path) }

        let actor = LvDBKeyFactory.makeActorKey(id: Data(repeating: 7, count: 8))
        try db.putData(Data(), forKey: actor)
        let digp = LvDBKeyFactory.makeDigpKey(x: 0, z: 0, dimension: .overworld)
        try db.putData(invalidKey ? Data() : Data([1]), forKey: invalidKey ? digp + Data([0]) : digp)

        await #expect(throws: LvDBError.self) {
            try await db.removeUnreferencedActors()
        }
        #expect(db.containsKey(actor))
    }

    @Test
    func cancellationLeavesActorsInPlace() async throws {
        let (db, path) = try Self.makeDatabase()
        defer { Self.close(db, path: path) }

        let actor = LvDBKeyFactory.makeActorKey(id: Data(repeating: 8, count: 8))
        try db.putData(Data(), forKey: actor)

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await db.removeUnreferencedActors()
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(db.containsKey(actor))
    }

    @Test(arguments: [false, true])
    func reportsPartialDeletionAndCanBeRetried(cancelAfterFirstBatch: Bool) async throws {
        let (db, path) = try Self.makeDatabase()
        defer { Self.close(db, path: path) }

        let firstBatchCount = 12000
        let count = firstBatchCount + 1
        let url = URL(fileURLWithPath: path).appendingPathComponent("test-candidates")
        let seed = LevelDBWriteBatch()
        var candidates = Data()
        for id in 0..<count {
            let bytes = UInt64(id).data
            candidates.append(bytes)
            seed.put(LvDBKeyFactory.makeActorKey(id: bytes), value: Data())
        }
        try db.writeBatch(seed)
        try candidates.write(to: url)

        let cleanup = Task {
            var writes = 0
            return try LevelDB.deleteActorCleanupCandidates(at: url, count: count) { batch in
                guard writes == 0 else { throw LvDBError.ioError("Test write failure") }

                try db.writeBatch(batch)
                writes += 1
                if cancelAfterFirstBatch {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        let error = try #require(await #expect(throws: ActorCleanupPartialFailure.self) { try await cleanup.value })
        #expect(error.deletedCount == firstBatchCount)
        if cancelAfterFirstBatch {
            #expect(error.underlyingError is CancellationError)
        } else {
            #expect(error.underlyingError as? LvDBError == .ioError("Test write failure"))
        }
        #expect(try await db.removeUnreferencedActors(dryRun: true) == 1)
        #expect(try await db.removeUnreferencedActors() == 1)
        #expect(try await db.removeUnreferencedActors() == 0)
    }

    private static func makeDatabase() throws -> (LevelDB, String) {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("actor-cleanup-\(UUID().uuidString)").path
        return try (LevelDB(dbPath: path, createIfMissing: true), path)
    }

    private static func close(_ db: LevelDB, path: String) {
        db.close()
        try? FileManager.default.removeItem(atPath: path)
    }
}
