//
// Created by yechentide on 2025/05/25
//

@testable import CoreBedrock
import Foundation
import Testing

struct ExtractTests {
    @Test
    func testGetStringKey() throws {
        let dbPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_lvdb_\(UUID().uuidString)")
            .path
        defer { try? FileManager.default.removeItem(atPath: dbPath) }

        let db = try LevelDB(dbPath: dbPath, createIfMissing: true)
        defer { db.close() }

        // Prepare test data
        let keyType = LvDBStringKeyType.localPlayer
        let value = "1.20.0"
        try db.putData(Data(value.utf8), forKey: Data(keyType.rawValue.utf8))

        // Execute test
        let result = db.getStringKey(type: keyType)
        #expect(result != nil)
        #expect(result == keyType.rawValue.data(using: .utf8))
    }

    @Test
    func testGetAllStringKeys() throws {
        let dbPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_lvdb_\(UUID().uuidString)")
            .path
        defer { try? FileManager.default.removeItem(atPath: dbPath) }

        let db = try LevelDB(dbPath: dbPath, createIfMissing: true)
        defer { db.close() }

        // Prepare test data
        let testKeys = [
            LvDBStringKeyType.localPlayer,
            LvDBStringKeyType.overworld,
            LvDBStringKeyType.scoreboard,
        ]

        for key in testKeys {
            try db.putData(Data("test".utf8), forKey: Data(key.rawValue.utf8))
        }

        // Execute test
        let keys = db.getAllStringKeys()
        #expect(keys.count == testKeys.count)

        // Test exclusion
        let excludeKeys = db.getAllStringKeys(exclude: [.localPlayer])
        #expect(excludeKeys.count == testKeys.count - 1)
    }

    @Test
    func testGetPointerAndActorKeys() throws {
        let dbPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_lvdb_\(UUID().uuidString)")
            .path
        defer { try? FileManager.default.removeItem(atPath: dbPath) }

        let db = try LevelDB(dbPath: dbPath, createIfMissing: true)
        defer { db.close() }

        // Prepare test data
        let x: Int32 = 0
        let z: Int32 = 0
        let dimension = MCDimension.overworld
        let keyPrefix = LvDBKeyFactory.makeBaseChunkKey(x: x, z: z, dimension: dimension)

        let digpKey = Data("digp".utf8) + keyPrefix
        let actorData = Data([0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08])
        try db.putData(actorData, forKey: digpKey)

        let actorKey = Data("actorprefix".utf8) + actorData
        try db.putData(Data("test".utf8), forKey: actorKey)

        // Execute test
        let keys = db.getPointerAndActorKeys(x: x, z: z, dimension: dimension)
        #expect(keys.count == 2)
        #expect(keys.contains(digpKey))
        #expect(keys.contains(actorKey))
    }

    @Test
    func getPointerAndActorKeysForEmptyDigest() throws {
        let dbPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_lvdb_\(UUID().uuidString)")
            .path
        defer { try? FileManager.default.removeItem(atPath: dbPath) }

        let db = try LevelDB(dbPath: dbPath, createIfMissing: true)
        defer { db.close() }

        let digpKey = LvDBKeyFactory.makeDigpKey(x: 0, z: 1, dimension: .overworld)
        #expect(db.getPointerAndActorKeys(x: 0, z: 1, dimension: .overworld).isEmpty)

        try db.putData(Data(), forKey: digpKey)
        #expect(db.getPointerAndActorKeys(x: 0, z: 1, dimension: .overworld) == [digpKey])
    }

    @Test
    func testGetChunkKeys() throws {
        let dbPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_lvdb_\(UUID().uuidString)")
            .path
        defer { try? FileManager.default.removeItem(atPath: dbPath) }

        let db = try LevelDB(dbPath: dbPath, createIfMissing: true)
        defer { db.close() }

        // Prepare test data
        let x: Int32 = 0
        let z: Int32 = 0
        let dimension = MCDimension.overworld
        let keyPrefix = LvDBKeyFactory.makeBaseChunkKey(x: x, z: z, dimension: dimension)

        // Add sub-chunk data
        let yIndex: Int8 = 0
        let subChunkKey = keyPrefix + LvDBChunkKeyType.subChunkPrefix(y: yIndex).tagByte.data + yIndex.data
        try db.putData(Data("test".utf8), forKey: subChunkKey)

        // Add other chunk data
        let finalizedStateKey = keyPrefix + LvDBChunkKeyType.finalizedState.tagByte.data
        try db.putData(Data("test".utf8), forKey: finalizedStateKey)

        let jigsawType = LvDBChunkKeyType.jigsawStructureBlueprint(id: 1)
        let jigsawKey = LvDBKeyFactory.makeChunkKey(base: keyPrefix, type: jigsawType)
        let netherKey = LvDBKeyFactory.makeChunkKey(x: x, z: z, dimension: .theNether, type: jigsawType)
        try db.putData(Data(), forKey: jigsawKey)
        try db.putData(Data(), forKey: netherKey)

        let keys = try db.getChunkKeys(x: x, z: z, dimension: dimension)
        #expect(Set(keys) == [subChunkKey, finalizedStateKey, jigsawKey])
    }

    @Test
    func testGetPrefixedKeys() throws {
        let dbPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_lvdb_\(UUID().uuidString)")
            .path
        defer { try? FileManager.default.removeItem(atPath: dbPath) }

        let db = try LevelDB(dbPath: dbPath, createIfMissing: true)
        defer { db.close() }

        // Prepare test data
        let prefix = Data("test".utf8)
        let key1 = prefix + Data("1".utf8)
        let key2 = prefix + Data("2".utf8)
        let otherKey = Data("other".utf8)

        try db.putData(Data("value1".utf8), forKey: key1)
        try db.putData(Data("value2".utf8), forKey: key2)
        try db.putData(Data("value3".utf8), forKey: otherKey)

        // Execute test
        let keys = try db.getPrefixedKeys(with: prefix)
        #expect(keys.count == 2)
        #expect(keys.contains(key1))
        #expect(keys.contains(key2))
    }
}
