//
// Created by yechentide on 2024/10/04
//

public import Foundation
import OSLog

// swiftformat:disable spaceAroundOperators

public enum LvDBKey: Sendable, Hashable {
    // swiftformat:disable consecutiveSpaces
    // Chunk and fixed string keys
    case chunk(Int32, Int32, MCDimension, LvDBChunkKeyType)
    case string(LvDBStringKeyType)         // "\(key string)"

    // Players
    case remotePlayer(String, String)      // "player_\(id)" or "player_\(type)_\(id)"
    case legacyConsolePlayer(String)       // "legacy_console_player_\(id)"

    // Villages and points of interest
    case village(String, String, String)   // "VILLAGE_\(Overworld)_\(id)_\(type)"
    case legacyVillage(String, String)     // "VILLAGE_\(id)_\(type)"
    case poiRegionRegistry(String)         // "poi.\(dimension).regions"
    case poiRegion(String, String, String) // "poi.\(dimension).regions.\(x).\(z)"

    // Actors
    case actorprefix(Data)                 // "actorprefix\(8-byte storage key)"
    case digp(Int32, Int32, MCDimension)   // "digp\(x)\(z)\(dimension)"

    // World and Realms data
    case map(Int64)                        // "map_\(id)"
    case structure(String)                 // "structuretemplate_\(namespace):\(name)"
    case positionTrack(String)             // "PosTrackDB-0xXXXXXXXX"
    case positionTrackLastID               // "PositionTrackDB-LastId"
    case realmsStoriesData(Data)           // "RealmsStoriesData_\(id)"

    // Chunk loading
    case tickingArea(String)               // "tickingarea_\(id)"
    case chunkLoadedRequest(String)        // "chunk_loaded_request_\(dimension)_\(id)"

    case unknown(Data)
    // swiftformat:enable consecutiveSpaces
}

public extension LvDBKey {
    /// - Precondition:
    ///   Key Format:
    ///   - ~local_player
    ///   - mobevents
    ///   - ......
    static func parseStringKey(data: Data) -> Self? {
        guard let type = LvDBStringKeyType.parse(data: data) else {
            return nil
        }

        return .string(type)
    }

    /// - Precondition:
    ///   Key Format:
    ///   - player_AAAAAAAA-1b0c-31c2-995a-XXXXXXXXXXXX
    ///   - player_BBBBBBBB-48be-3f36-a7fd-XXXXXXXXXXXX
    ///   - player_server_CCCCCCCC-6a84-4337-83f4-XXXXXXXXXXXX
    static func parseRemotePlayerKey(data: Data) -> Self? {
        let prefix = "player_"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              let keyString = String(data: data[prefix.count...], encoding: .utf8)
        else {
            return nil
        }

        let parts = keyString.split(separator: "_")
        if parts.count == 1 {
            return Self.remotePlayer("", "\(parts[0])")
        }
        if parts.count == 2 {
            return Self.remotePlayer("\(parts[0])", "\(parts[1])")
        }
        return nil
    }

    internal static func parseLegacyConsolePlayerKey(data: Data) -> Self? {
        let prefix = "legacy_console_player_"
        guard data.starts(with: prefix.utf8),
              let id = String(data: data.dropFirst(prefix.utf8.count), encoding: .utf8),
              !id.isEmpty
        else { return nil }

        return .legacyConsolePlayer(id)
    }

    /// - Precondition:
    ///   Key Format:
    ///   - map_\(id)
    ///   - id = Int64 = 0x2D_33_30_30_36_34_37_37_31_30_36_37
    static func parseMapKey(data: Data) -> Self? {
        let prefix = "map_"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              let stringID = String(data: data[prefix.count...], encoding: .utf8),
              let id = Int64(stringID)
        else {
            return nil
        }

        return Self.map(id)
    }

    /// - Precondition:
    ///   Key Format:
    ///   - VILLAGE_Overworld_XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX_DWELLERS
    ///   - VILLAGE_Overworld_XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX_INFO
    ///   - VILLAGE_Overworld_XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX_PLAYERS
    ///   - VILLAGE_Overworld_XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX_POI
    static func parseVillageKey(data: Data) -> Self? {
        let prefix = "VILLAGE_"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              let keyString = String(data: data[prefix.count...], encoding: .utf8)
        else {
            return nil
        }

        let parts = keyString.split(separator: "_")
        if parts.count == 2 {
            return Self.legacyVillage("\(parts[0])", "\(parts[1])")
        }
        if parts.count == 3 {
            return Self.village("\(parts[0])", "\(parts[1])", "\(parts[2])")
        }

        return nil
    }

    internal static func parsePOIKey(data: Data) -> Self? {
        guard data.starts(with: "poi.".utf8), let string = String(data: data, encoding: .utf8) else { return nil }

        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 || parts.count == 5,
              parts[2] == "regions", Self.isASCIIDecimal(parts[1])
        else { return nil }

        let dimension = String(parts[1])
        if parts.count == 3 { return .poiRegionRegistry(dimension) }
        guard Self.isASCIIDecimal(parts[3], signed: true), Self.isASCIIDecimal(parts[4], signed: true) else {
            return nil
        }

        return .poiRegion(dimension, String(parts[3]), String(parts[4]))
    }

    private static func isASCIIDecimal(_ string: Substring, signed: Bool = false) -> Bool {
        let digits = signed && string.first == "-" ? string.dropFirst() : string
        return !digits.isEmpty && digits.utf8.allSatisfy { (48...57).contains($0) }
    }

    /// - Precondition:
    ///   Key Format:
    ///   - structuretemplate_\(namespace):\(name)
    static func parseStructureKey(data: Data) -> Self? {
        let prefix = "structuretemplate_"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              let name = String(data: data[prefix.count...], encoding: .utf8),
              name.contains(":")
        else {
            return nil
        }

        return Self.structure(name)
    }

    /// - Precondition:
    ///   Key Format:
    ///   - actorprefix\(id)
    ///   - id = Int64 = 0x00_00_00_06_00_00_00_01
    static func parseActorKey(data: Data) -> Self? {
        let prefix = "actorprefix"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              data.count == prefix.count + 8
        else {
            return nil
        }

        return Self.actorprefix(Data(data[prefix.count...]))
    }

    /// - Precondition:
    ///   Key Format:
    ///   - digp\(chunkX)\(chunkZ)\(dimension)?
    static func parseDigpKey(data: Data) -> Self? {
        let prefix = "digp"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              [12, 16].contains(data.count),
              let chunkX = data[4..<8].int32,
              let chunkZ = data[8..<12].int32
        else {
            return nil
        }

        if data.count == 12 {
            return .digp(chunkX, chunkZ, .overworld)
        }
        if let raw = data[12..<16].int32, let dimension = MCDimension(rawValue: raw) {
            return .digp(chunkX, chunkZ, dimension)
        }
        return nil
    }

    /// - Precondition:
    ///   Key Format:
    ///   - RealmsStoriesData_\(id)
    static func parseRealmsStoriesDataKey(data: Data) -> Self? {
        let prefix = "RealmsStoriesData_"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8)
        else {
            return nil
        }

        let idData = data[prefix.count...]
        return Self.realmsStoriesData(idData)
    }

    static func parsePositionTrackKey(data: Data) -> Self? {
        let lastID = Data("PositionTrackDB-LastId".utf8)
        if data == lastID {
            return .positionTrackLastID
        }

        let prefix = "PosTrackDB-"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              let id = String(data: data[prefix.count...], encoding: .utf8)
        else {
            return nil
        }

        return .positionTrack(id)
    }

    static func parseTickingAreaKey(data: Data) -> Self? {
        let prefix = "tickingarea_"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              let id = String(data: data[prefix.count...], encoding: .utf8)
        else { return nil }

        return .tickingArea(id)
    }

    static func parseChunkLoadedRequestKey(data: Data) -> Self? {
        let prefix = "chunk_loaded_request_"
        guard data.count > prefix.count,
              prefix == String(data: data[..<prefix.count], encoding: .utf8),
              let id = String(data: data[prefix.count...], encoding: .utf8)
        else { return nil }

        return .chunkLoadedRequest(id)
    }

    /// - Precondition:
    ///   Key Format:
    ///   - \(chunkX)\(chunkZ)\(dimension)?\(chunkType)\(subChunkPrefix)?
    ///   - [chunkX][chunkZ][dimension][0x78][structureID]
    static func parseChunkKey(data: Data) -> Self? {
        guard let chunk = LvDBChunkKey(chunkData: data),
              let type = LvDBChunkKeyType(tagByte: chunk.tag, suffix: chunk.suffix)
        else { return nil }

        return .chunk(chunk.x, chunk.z, chunk.dimension, type)
    }

    static func parse(data: Data) -> Self {
        let parsers: [(Data) -> Self?] = [
            Self.parseStringKey,
            Self.parseRemotePlayerKey,
            Self.parseLegacyConsolePlayerKey,
            Self.parseMapKey,
            Self.parseVillageKey,
            Self.parseStructureKey,
            Self.parseActorKey,
            Self.parseDigpKey,
            Self.parseRealmsStoriesDataKey,
            Self.parsePositionTrackKey,
            Self.parseTickingAreaKey,
            Self.parseChunkLoadedRequestKey,
            Self.parsePOIKey,
            Self.parseChunkKey,
        ]
        if let key = parsers.lazy.compactMap({ $0(data) }).first {
            return key
        }
        CBLogger.warning("Unknown Leveldb Key: \(data.hexString)")
        return Self.unknown(data)
    }

    var isNBTKey: Bool {
        switch self {
        case let .chunk(_, _, _, type):
            switch type {
            case .blockEntity, .entity, .pendingTicks, .randomTicks:
                true
            default:
                false
            }
        case let .string(strType):
            switch strType {
            case .localPlayer, .autonomousEntities, .biomeData,
                 .levelChunkMetaDataDictionary, .mobevents,
                 .overworld, .nether, .theEnd, .schedulerWT, .scoreboard,
                 .dynamicProperties, .worldClocks, .portals, .dimension0, .dimension1, .dimension2,
                 .mVillages, .legacyVillages, .editorLocalPlayer, .biomeIDsTable, .dimensionNameIDTable:
                true
            default:
                false
            }
        case .remotePlayer, .legacyConsolePlayer, .map, .village, .legacyVillage, .structure, .actorprefix,
             .positionTrack, .positionTrackLastID:
            true
        case .tickingArea, .chunkLoadedRequest:
            true
        default:
            false
        }
    }

    var isCompoundListKey: Bool {
        if case let .chunk(_, _, _, type) = self {
            switch type {
            case .entity, .blockEntity: return true
            default: return false
            }
        }
        return false
    }

    var data: Data {
        switch self {
        case let .chunk(x, z, dimension, type):
            return LvDBKeyFactory.makeChunkKey(x: x, z: z, dimension: dimension, type: type)
        case let .string(t):
            return t.rawValue.data(using: .utf8)!
        case let .remotePlayer(type, id):
            if type.isEmpty {
                return Data("player_\(id)".utf8)
            }
            return Data("player_\(type)_\(id)".utf8)
        case let .legacyConsolePlayer(id):
            return Data("legacy_console_player_\(id)".utf8)
        case let .map(id):
            return Data("map_\(id)".utf8)
        case let .village(dimension, id, type):
            return Data("VILLAGE_\(dimension)_\(id)_\(type)".utf8)
        case let .legacyVillage(id, type):
            return Data("VILLAGE_\(id)_\(type)".utf8)
        case let .structure(name):
            return Data("structuretemplate_\(name)".utf8)
        case let .actorprefix(id):
            return Data("actorprefix".utf8) + id
        case let .digp(x, z, d):
            var keyData = Data("digp".utf8) + x.data + z.data
            if d != .overworld {
                keyData += d.rawValue.data
            }
            return keyData
        case let .realmsStoriesData(data):
            return Data("RealmsStoriesData_".utf8) + data
        case let .tickingArea(id):
            return Data("tickingarea_\(id)".utf8)
        case let .chunkLoadedRequest(id):
            return Data("chunk_loaded_request_\(id)".utf8)
        case let .positionTrack(id):
            return Data("PosTrackDB-\(id)".utf8)
        case .positionTrackLastID:
            return Data("PositionTrackDB-LastId".utf8)
        case let .poiRegionRegistry(dimension):
            return Data("poi.\(dimension).regions".utf8)
        case let .poiRegion(dimension, x, z):
            return Data("poi.\(dimension).regions.\(x).\(z)".utf8)
        case let .unknown(data):
            return data
        }
    }
}

// swiftformat:enable spaceAroundOperators
