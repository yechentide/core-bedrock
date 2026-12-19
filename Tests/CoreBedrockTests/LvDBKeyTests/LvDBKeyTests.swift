//
// Created by yechentide on 2025/05/25
//

@testable import CoreBedrock
import Foundation
import Testing

struct LvDBKeyTests {
    /// Test parsing of subChunk key
    @Test
    func parseSubChunkKey() {
        // Missing the required Y byte
        let keyType1 = UInt8(0x2F)
        let data1 = Data([
            0x01, 0x00, 0x00, 0x00, // chunkX = 1
            0x02, 0x00, 0x00, 0x00, // chunkZ = 2
            keyType1, // subChunkType = Data
        ])
        let key1 = LvDBKey.parse(data: data1)
        if case let .unknown(data) = key1 {
            #expect(data == data1)
        } else {
            Issue.record("Failed to parse unknown key")
        }

        // Test subChunk key with dimension and Y (14 bytes)
        let keyType2 = UInt8(0x2F)
        let data2 = Data([
            0x01, 0x00, 0x00, 0x00, // chunkX = 1
            0x02, 0x00, 0x00, 0x00, // chunkZ = 2
            0x01, 0x00, 0x00, 0x00, // dimension = theNether
            keyType2, // subChunkType = SubChunkPrefix
            0x03, // y = 3
        ])
        let key2 = LvDBKey.parse(data: data2)
        #expect(key2 == .chunk(1, 2, .theNether, .subChunkPrefix(y: 3)))
        #expect(key2.data == data2)

        var explicitOverworld = data2
        explicitOverworld[8] = 0
        explicitOverworld[13] = 0xFC
        #expect(LvDBKey.parse(data: explicitOverworld) == .chunk(1, 2, .overworld, .subChunkPrefix(y: -4)))
    }

    /// Test parsing of string key
    @Test
    func parseStringKey() {
        let data = Data(LvDBStringKeyType.localPlayer.rawValue.utf8)
        let key = LvDBKey.parse(data: data)
        if case let .string(type) = key {
            #expect(type == .localPlayer)
        } else {
            Issue.record("Failed to parse village key")
        }
    }

    @Test
    func parseVillageKeyWithDimension() {
        let villageID = "XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX"
        let data = Data("VILLAGE_Overworld_\(villageID)_INFO".utf8)
        let key = LvDBKey.parse(data: data)

        if case let .village(dimension, id, type) = key {
            #expect(dimension == "Overworld")
            #expect(id == villageID)
            #expect(type == "INFO")
        } else {
            Issue.record("Failed to parse village key with dimension")
        }
    }

    @Test
    func parseLegacyOverworldVillageKeyWithoutDimension() {
        let villageID = "XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX"
        let legacyData = Data("VILLAGE_\(villageID)_INFO".utf8)
        let key = LvDBKey.parse(data: legacyData)

        if case let .legacyVillage(id, type) = key {
            #expect(id == villageID)
            #expect(type == "INFO")
            #expect(key.data == legacyData)
        } else {
            Issue.record("Failed to parse legacy overworld village key without dimension")
        }
    }

    /// Test isNBTKey property
    @Test
    func testIsNBTKey() {
        let blockEntityKey = LvDBKey.chunk(0, 0, .overworld, .blockEntity)
        #expect(blockEntityKey.isNBTKey == true)

        let dataKey = LvDBKey.chunk(0, 0, .overworld, .data3D)
        #expect(dataKey.isNBTKey == false)

        let villageKey = LvDBKey.village("Overworld", "XXXXXXXX", "INFO")
        #expect(villageKey.isNBTKey == true)
    }

    @Test(arguments: ["portals", "dimension0", "mVillages", "villages"])
    func recognizesSingleCompoundKeys(_ rawKey: String) {
        let key = LvDBKey.parse(data: Data(rawKey.utf8))
        #expect(key.isNBTKey)
        #expect(!key.isCompoundListKey)
    }

    @Test
    func biomeStateIsNotNBT() {
        let rawKey = Data([0, 0, 0, 0, 0, 0, 0, 0, 0x35])
        let key = LvDBKey.parse(data: rawKey)
        #expect(key == .chunk(0, 0, .overworld, .biomeState))
        #expect(!key.isNBTKey)
        #expect(!key.isCompoundListKey)
    }

    /// Test isCompoundListKey property
    @Test
    func testIsCompoundListKey() {
        let entityKey = LvDBKey.chunk(0, 0, .overworld, .entity)
        #expect(entityKey.isCompoundListKey == true)

        let blockEntityKey = LvDBKey.chunk(0, 0, .overworld, .blockEntity)
        #expect(blockEntityKey.isCompoundListKey == true)

        let dataKey = LvDBKey.chunk(0, 0, .overworld, .data3D)
        #expect(dataKey.isCompoundListKey == false)
    }

    @Test
    func parseActorAndPositionKeysLosslessly() {
        let actorID = Data([0xFF, 0x00, 0x01, 0x80, 0x11, 0x22, 0x33, 0x44])
        let actorKey = Data("actorprefix".utf8) + actorID
        #expect(LvDBKey.parse(data: actorKey).data == actorKey)

        let trackKey = Data("PosTrackDB-0x00000003".utf8)
        #expect(LvDBKey.parse(data: trackKey).data == trackKey)
        let lastID = Data("PositionTrackDB-LastId".utf8)
        #expect(LvDBKey.parse(data: lastID).data == lastID)

        let tickingArea = Data("tickingarea_1597ce40-382e-42da-96ed-d439af5bc6d4".utf8)
        #expect(LvDBKey.parse(data: tickingArea).data == tickingArea)
        let loadedRequest = Data("chunk_loaded_request_Overworld_0000000000".utf8)
        #expect(LvDBKey.parse(data: loadedRequest).data == loadedRequest)
        let structure = Data("structuretemplate_oreville_wb:example".utf8)
        #expect(LvDBKey.parse(data: structure).data == structure)
    }

    @Test
    func jigsawBlueprintKeyKeepsExplicitDimensionAndStructureID() {
        let bytes: [UInt8] = [
            0xFE, 0xFF, 0xFF, 0xFF, 0x03, 0x00, 0x00, 0x00, // x = -2, z = 3
            0x00, 0x00, 0x00, 0x00, 0x78, // Explicit Overworld dimension, type
            0x08, 0x07, 0x06, 0x05, 0x04, 0x03, 0x02, 0xF1,
        ]
        let type = LvDBChunkKeyType.jigsawStructureBlueprint(id: 0xF102_0304_0506_0708)
        let expected = LvDBKey.chunk(-2, 3, .overworld, type)
        let parsed = LvDBKey.parse(data: Data(bytes))
        #expect(parsed == expected)
        #expect(parsed.data == Data(bytes))
        #expect(!parsed.isNBTKey)
        #expect(LvDBKeyFactory.makeChunkKey(
            x: -2, z: 3, dimension: .overworld, type: type
        ) == Data(bytes))

        var nether = bytes
        nether[8] = 1
        let netherKey = LvDBKey.chunk(-2, 3, .theNether, type)
        #expect(LvDBKey.parse(data: Data(nether)) == netherKey)
    }

    @Test
    func rejectsJigsawBlueprintKeyWithoutRequiredFields() {
        let base = Data(repeating: 0, count: 8)
        let tag = Data([0x78])
        let dimension = Data(repeating: 0, count: 4)
        let structureID = Data(repeating: 0, count: 8)
        for malformed in [base + tag, base + dimension + tag, base + tag + structureID] {
            #expect(LvDBKey.parseChunkKey(data: malformed) == nil)
        }
    }

    @Test
    func rejectsUnexpectedSuffixAndPreservesUnknownOrdinaryChunkTags() {
        let base = Data(repeating: 0, count: 8)
        let extraByte = base + Data([0x31, 0x00])
        #expect(LvDBKey.parseChunkKey(data: extraByte) == nil)
        #expect(LvDBChunkKey(data: extraByte) == nil)
        let futureKey = base + Data([0x7F])
        #expect(LvDBKey.parseChunkKey(data: futureKey) == nil)
        #expect(LvDBChunkKey(data: futureKey)?.tag == 0x7F)
    }

    @Test(arguments: ["", "server"])
    func recognizesRemotePlayerKey(type: String) {
        let id = "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA"
        let key = type.isEmpty ? "player_\(id)" : "player_\(type)_\(id)"
        let bytes = Data(key.utf8)
        let expected = LvDBKey.remotePlayer(type, id)

        #expect(LvDBKey.parseRemotePlayerKey(data: bytes) == expected)
        #expect(LvDBKey.parse(data: bytes) == expected)
        #expect(expected.data == bytes)
        #expect(expected.isNBTKey)
    }

    @Test
    func recognizesLegacyConsolePlayerKey() {
        let rawKey = Data("legacy_console_player_example_123".utf8)
        let key = LvDBKey.parse(data: rawKey)
        #expect(key == .legacyConsolePlayer("example_123"))
        #expect(key.data == rawKey)
        #expect(key.isNBTKey)
        #expect(!key.isCompoundListKey)
        let empty = Data("legacy_console_player_".utf8)
        #expect(LvDBKey.parse(data: empty) == .unknown(empty))
    }

    @Test(arguments: [
        LvDBStringKeyType.editorLocalPlayer, .dimension1, .dimension2, .biomeIDsTable, .dimensionNameIDTable,
    ])
    func recognizesAdditionalFixedNBTKeys(_ type: LvDBStringKeyType) {
        let raw = Data(type.rawValue.utf8)
        #expect(LvDBKey.parse(data: raw) == .string(type))
        #expect(LvDBKey.string(type).isNBTKey)
        #expect(!LvDBKey.string(type).isCompoundListKey)
    }

    @Test
    func recognizesAdditionalNonNBTKeys() {
        let keys: [(String, LvDBKey)] = [
            ("poi_types", .string(.poiTypes)),
            ("poi.0.regions", .poiRegionRegistry("0")),
            ("poi.02.regions.-2.003", .poiRegion("02", "-2", "003")),
            ("LevelSpawnWasFixed", .string(.levelSpawnWasFixed)),
            ("DedicatedServerForcedCorruption", .string(.dedicatedServerForcedCorruption)),
        ]
        for (raw, key) in keys {
            let bytes = Data(raw.utf8)
            #expect(LvDBKey.parse(data: bytes) == key)
            #expect(key.data == bytes)
            #expect(!key.isNBTKey)
        }
        for raw in ["poi..regions", "poi.0.regions.-.0", "poi.0.regions.1"] {
            let bytes = Data(raw.utf8)
            #expect(LvDBKey.parse(data: bytes) == .unknown(bytes))
        }
    }

    /// Test keyData generation
    @Test
    func keyDataGeneration() {
        // Test subChunk key
        let subChunkKey = LvDBKey.chunk(1, 2, .overworld, .subChunkPrefix(y: -4))
        let expectedData = Data([
            0x01, 0x00, 0x00, 0x00, // chunkX = 1
            0x02, 0x00, 0x00, 0x00, // chunkZ = 2
            0x2F, 0xFC, // type and signed Y
        ])
        #expect(subChunkKey.data == expectedData)

        // Test village key
        let villageKey = LvDBKey.village("Overworld", "XXXXXXXX", "INFO")
        let expectedVillageData = Data("VILLAGE_Overworld_XXXXXXXX_INFO".utf8)
        #expect(villageKey.data == expectedVillageData)
    }
}
