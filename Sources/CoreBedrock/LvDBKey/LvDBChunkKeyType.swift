//
// Created by yechentide on 2024/10/04
//

public import Foundation

/// Bedrock LevelDB chunk record type, including any bytes after the tag.
///
///   [Chunk key format](https://minecraft.fandom.com/wiki/Bedrock_Edition_level_format)
///
///   [Non-Actor Data Chunk Key IDs](https://docs.microsoft.com/en-us/minecraft/creator/documents/actorstorage)
public enum LvDBChunkKeyType: Sendable, Hashable, Codable {
    public static let keyTypeStartWith: UInt8 = 0x2B
    private static let subChunkPrefixTagByte: UInt8 = 0x2F
    private static let jigsawStructureBlueprintTagByte: UInt8 = 0x78

    // swiftformat:disable consecutiveSpaces

    case data3D
    case chunkVersion
    case subChunkPrefix(y: Int8)              // Terrain for a 16×16×16 subchunk
    case blockEntity                          // Block entity data (little-endian NBT)
    case pendingTicks                         // Pending tick data (little-endian NBT)
    case biomeState
    case finalizedState                       // A 32-bit little endian integer
    case conversionData
    case borderBlocks                         // Education Edition Feature
    case hardcodedSpawners                    // Bounding boxes for structure spawns stored in binary format
    case randomTicks                          // Random tick data (little-endian NBT)
    case checkSums                            // xxHash checksums of other chunk records
    case generationSeed
    case metaDataHash
    case blendingData
    case actorDigestVersion
    case aabbVolumes
    case jigsawStructureBlueprint(id: UInt64) // Requires an explicit dimension and a trailing 8-byte structure ID.
    case data2D                               // Biomes and elevation
    case entity                               // Entity data (little-endian NBT)
    case legacyData2D
    case legacyTerrain                        // Terrain for an entire chunk
    case legacyBlockExtraData
    case generatedPreCavesAndCliffsBlending   // not used, DON'T REMOVE
    case blendingBiomeHeight                  // not used, DON'T REMOVE
    case legacyChunkVersion

    public var tagByte: UInt8 {
        switch self {
        case .data3D:                             0x2B
        case .chunkVersion:                       0x2C
        case .subChunkPrefix:                     Self.subChunkPrefixTagByte
        case .blockEntity:                        0x31
        case .pendingTicks:                       0x33
        case .biomeState:                         0x35
        case .finalizedState:                     0x36
        case .conversionData:                     0x37
        case .borderBlocks:                       0x38
        case .hardcodedSpawners:                  0x39
        case .randomTicks:                        0x3A
        case .checkSums:                          0x3B
        case .generationSeed:                     0x3C
        case .metaDataHash:                       0x3F
        case .blendingData:                       0x40
        case .actorDigestVersion:                 0x41
        case .aabbVolumes:                        0x77
        case .jigsawStructureBlueprint:           Self.jigsawStructureBlueprintTagByte
        case .data2D:                             0x2D
        case .entity:                             0x32
        case .legacyData2D:                       0x2E
        case .legacyTerrain:                      0x30
        case .legacyBlockExtraData:               0x34
        case .generatedPreCavesAndCliffsBlending: 0x3D
        case .blendingBiomeHeight:                0x3E
        case .legacyChunkVersion:                 0x76
        }
    }

    // swiftformat:enable consecutiveSpaces

    /// Bytes after the type tag, if any.
    public var suffixData: Data? {
        switch self {
        case let .subChunkPrefix(y): y.data
        case let .jigsawStructureBlueprint(id): id.data
        default: nil
        }
    }

    public var subChunkY: Int8? {
        guard case let .subChunkPrefix(y) = self else { return nil }

        return y
    }

    static func isJigsaw(tagByte: UInt8) -> Bool {
        tagByte == Self.jigsawStructureBlueprintTagByte
    }

    static func suffixLength(for tag: UInt8) -> Int {
        switch tag {
        case Self.subChunkPrefixTagByte: 1
        case Self.jigsawStructureBlueprintTagByte: 8
        default: 0
        }
    }

    // One branch per wire tag keeps the byte-to-case mapping explicit.
    // swiftlint:disable:next cyclomatic_complexity
    public init?(tagByte: UInt8, suffix: Data = Data()) {
        guard suffix.count == Self.suffixLength(for: tagByte) else { return nil }

        switch tagByte {
        case 0x2B: self = .data3D
        case 0x2C: self = .chunkVersion
        case Self.subChunkPrefixTagByte: self = .subChunkPrefix(y: suffix.int8)
        case 0x31: self = .blockEntity
        case 0x33: self = .pendingTicks
        case 0x35: self = .biomeState
        case 0x36: self = .finalizedState
        case 0x37: self = .conversionData
        case 0x38: self = .borderBlocks
        case 0x39: self = .hardcodedSpawners
        case 0x3A: self = .randomTicks
        case 0x3B: self = .checkSums
        case 0x3C: self = .generationSeed
        case 0x3F: self = .metaDataHash
        case 0x40: self = .blendingData
        case 0x41: self = .actorDigestVersion
        case 0x77: self = .aabbVolumes
        case Self.jigsawStructureBlueprintTagByte:
            guard let id = suffix.uint64 else { return nil }

            self = .jigsawStructureBlueprint(id: id)
        case 0x2D: self = .data2D
        case 0x32: self = .entity
        case 0x2E: self = .legacyData2D
        case 0x30: self = .legacyTerrain
        case 0x34: self = .legacyBlockExtraData
        case 0x3D: self = .generatedPreCavesAndCliffsBlending
        case 0x3E: self = .blendingBiomeHeight
        case 0x76: self = .legacyChunkVersion
        default: return nil
        }
    }
}
