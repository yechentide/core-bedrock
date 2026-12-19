//
// Created by yechentide on 2024/10/04
//

public import Foundation

// swiftformat:disable consecutiveSpaces spaceAroundOperators redundantRawValues

public enum LvDBStringKeyType: String, CaseIterable, Sendable, Hashable, Codable {
    // Players
    case localPlayer                     = "~local_player"
    case editorLocalPlayer               = "~local_player.Editor"

    // Dimensions and world data
    case overworld                       = "Overworld"
    case nether                          = "Nether"
    case theEnd                          = "TheEnd"
    case dimensionNameIDTable            = "DimensionNameIdTable"
    case biomeData                       = "BiomeData"
    case biomeIDsTable                   = "BiomeIdsTable"
    case levelChunkMetaDataDictionary    = "LevelChunkMetaDataDictionary"

    // Entities and points of interest
    case autonomousEntities              = "AutonomousEntities"
    case mobevents                       = "mobevents"
    case portals                         = "portals"
    case poiTypes                        = "poi_types"

    // World state
    case dynamicProperties               = "DynamicProperties"
    case scoreboard                      = "scoreboard"
    case schedulerWT                     = "schedulerWT"
    case worldClocks                     = "WorldClocks"

    // Legacy and development keys
    case dimension0                      = "dimension0"
    case dimension1                      = "dimension1"
    case dimension2                      = "dimension2"
    case flatworldlayers                 = "game_flatworldlayers"        // Info about the flat world before 1.5, it has been moved to level.dat // swiftlint:disable:this line_length
    case mVillages                       = "mVillages"                   // Info about old villages before 1.11
    case legacyVillages                  = "villages"
    case levelSpawnWasFixed              = "LevelSpawnWasFixed"
    case dedicatedServerForcedCorruption = "DedicatedServerForcedCorruption"

    public static func parse(data: Data) -> Self? {
        guard let str = String(data: data, encoding: .utf8), let key = Self(rawValue: str) else { return nil }

        return key
    }
}

// swiftformat:enable consecutiveSpaces spaceAroundOperators redundantRawValues
