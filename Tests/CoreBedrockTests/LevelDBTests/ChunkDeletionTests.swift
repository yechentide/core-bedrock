//
// Created by yechentide on 2026/08/02
//

@testable import CoreBedrock
import Foundation
import Testing

struct ChunkDeletionTests {
    @Test
    func deletingChunkRemovesChunkRecordsAndMalformedDigp() async throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("chunk-deletion-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let db = try LevelDB(dbPath: path, createIfMissing: true)
        defer { db.close() }

        let x: Int32 = 12
        let z: Int32 = -3
        let subchunk = LvDBKeyFactory.makeChunkKey(
            x: x, z: z, dimension: .overworld, type: .subChunkPrefix(y: 0)
        )
        let blockEntities = LvDBKeyFactory.makeChunkKey(
            x: x, z: z, dimension: .overworld, type: .blockEntity
        )
        let digp = LvDBKeyFactory.makeDigpKey(x: x, z: z, dimension: .overworld)
        try db.putData(Data([0x01]), forKey: subchunk)
        try db.putData(Data([0x0A]), forKey: blockEntities)
        try db.putData(Data([0x01, 0x02, 0x03]), forKey: digp) // malformed actor list

        for try await _ in db.deleteChunksWithinRange(
            in: .overworld, fromChunkX: x, fromChunkZ: z, toChunkX: x, toChunkZ: z
        ) {}

        #expect(!db.containsKey(subchunk))
        #expect(!db.containsKey(blockEntities))
        #expect(!db.containsKey(digp))
    }

    enum DeletionScope: CaseIterable, Sendable {
        case withinRange, outsideRange, matching, all
    }

    @Test(arguments: DeletionScope.allCases)
    func deletingChunkRemovesDigpButPreservesActorRecords(scope: DeletionScope) async throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("chunk-actor-deletion-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let db = try LevelDB(dbPath: path, createIfMissing: true)
        defer { db.close() }

        let x: Int32 = 7
        let z: Int32 = 9
        let sharedID = Data(repeating: 0x11, count: 8)
        let otherID = Data(repeating: 0x22, count: 8)
        let digp = LvDBKeyFactory.makeDigpKey(x: x, z: z, dimension: .overworld)
        let distantDigp = LvDBKeyFactory.makeDigpKey(x: 100, z: 100, dimension: .overworld)
        let netherDigp = LvDBKeyFactory.makeDigpKey(x: x, z: z, dimension: .theNether)
        let sharedActor = LvDBKeyFactory.makeActorKey(id: sharedID)
        let otherActor = LvDBKeyFactory.makeActorKey(id: otherID)
        let actorData = Data([0x0A, 0x00, 0x00, 0x00])
        try db.putData(sharedID + otherID, forKey: digp)
        try db.putData(sharedID, forKey: distantDigp)
        try db.putData(sharedID, forKey: netherDigp)
        try db.putData(actorData, forKey: sharedActor)
        try db.putData(actorData, forKey: otherActor)

        let events = switch scope {
        case .withinRange:
            db.deleteChunksWithinRange(in: .overworld, fromChunkX: x, fromChunkZ: z, toChunkX: x, toChunkZ: z)
        case .outsideRange:
            db.deleteChunksOutsideRange(in: .overworld, fromChunkX: 100, fromChunkZ: 100, toChunkX: 100, toChunkZ: 100)
        case .matching:
            db.deleteChunks(in: .overworld, matching: { $0 == x && $1 == z })
        case .all:
            db.deleteAllChunks(in: .overworld)
        }
        for try await _ in events {}

        #expect(!db.containsKey(digp))
        #expect(db.containsKey(distantDigp) == (scope != .all))
        #expect(try db.data(forKey: netherDigp) == sharedID)
        #expect(try db.data(forKey: sharedActor) == actorData)
        #expect(try db.data(forKey: otherActor) == actorData)
    }

    @Test(arguments: DeletionScope.allCases)
    func deletesJigsawBlueprintsOnlyForSelectedChunks(scope: DeletionScope) async throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("jigsaw-chunk-deletion-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let db = try LevelDB(dbPath: path, createIfMissing: true)
        defer { db.close() }

        let target = LvDBKey.chunk(7, 9, .overworld, .jigsawStructureBlueprint(id: 1)).data
        let anotherBlueprint = LvDBKey.chunk(7, 9, .overworld, .jigsawStructureBlueprint(id: 2)).data
        let distant = LvDBKey.chunk(100, 100, .overworld, .jigsawStructureBlueprint(id: 1)).data
        let nether = LvDBKey.chunk(7, 9, .theNether, .jigsawStructureBlueprint(id: 1)).data
        let value = Data([0x01, 0x02, 0x03])
        for key in [target, anotherBlueprint, distant, nether] {
            try db.putData(value, forKey: key)
        }

        let events = switch scope {
        case .withinRange:
            db.deleteChunksWithinRange(in: .overworld, fromChunkX: 7, fromChunkZ: 9, toChunkX: 7, toChunkZ: 9)
        case .outsideRange:
            db.deleteChunksOutsideRange(in: .overworld, fromChunkX: 100, fromChunkZ: 100, toChunkX: 100, toChunkZ: 100)
        case .matching:
            db.deleteChunks(in: .overworld, matching: { $0 == 7 && $1 == 9 })
        case .all:
            db.deleteAllChunks(in: .overworld)
        }
        for try await _ in events {}

        #expect(!db.containsKey(target))
        #expect(!db.containsKey(anotherBlueprint))
        #expect(db.containsKey(distant) == (scope != .all))
        #expect(try db.data(forKey: nether) == value)
    }

    @Test
    func selectiveDeletionPreservesChunksRejectedByPredicate() async throws {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("selective-chunk-deletion-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let db = try LevelDB(dbPath: path, createIfMissing: true)
        defer { db.close() }

        let deleted = (x: Int32(-4), z: Int32(8))
        let preserved = (x: Int32(9), z: Int32(-2))
        let deletedKey = LvDBKeyFactory.makeChunkKey(
            x: deleted.x, z: deleted.z, dimension: .overworld, type: .chunkVersion
        )
        let preservedKey = LvDBKeyFactory.makeChunkKey(
            x: preserved.x, z: preserved.z, dimension: .overworld, type: .chunkVersion
        )
        try db.putData(Data([1]), forKey: deletedKey)
        try db.putData(Data([1]), forKey: preservedKey)

        for try await _ in db.deleteChunks(
            in: .overworld,
            matching: { x, z in x != preserved.x || z != preserved.z }
        ) {}

        #expect(!db.containsKey(deletedKey))
        #expect(db.containsKey(preservedKey))
    }
}
