//
// Created by yechentide on 2026/08/02
//

//
// A structural LevelDB chunk key. Unlike `LvDBKey`, this type accepts unknown
// record tags so bulk operations can preserve future Bedrock data.
//

import Foundation

struct LvDBChunkKey: Sendable, Hashable {
    let x: Int32
    let z: Int32
    let dimension: MCDimension
    let tag: UInt8
    let suffix: Data

    init?(data: Data) {
        // Some fixed string keys happen to be 9 bytes long and therefore have
        // the same length as an overworld chunk key (for example `BiomeData`).
        // Classify known non-chunk keys first to avoid destructive callers
        // treating them as chunk records.
        guard LvDBKey.parseStringKey(data: data) == nil,
              LvDBKey.parseRemotePlayerKey(data: data) == nil,
              LvDBKey.parseMapKey(data: data) == nil,
              LvDBKey.parseVillageKey(data: data) == nil,
              LvDBKey.parseStructureKey(data: data) == nil,
              LvDBKey.parseActorKey(data: data) == nil,
              LvDBKey.parseDigpKey(data: data) == nil,
              LvDBKey.parseRealmsStoriesDataKey(data: data) == nil,
              LvDBKey.parsePositionTrackKey(data: data) == nil,
              LvDBKey.parseTickingAreaKey(data: data) == nil,
              LvDBKey.parseChunkLoadedRequestKey(data: data) == nil,
              LvDBKey.parseLegacyConsolePlayerKey(data: data) == nil,
              LvDBKey.parsePOIKey(data: data) == nil
        else {
            return nil
        }

        self.init(chunkData: data)
    }

    /// Parses the binary shape only; callers must rule out named keys first.
    init?(chunkData data: Data) {
        let hasDimension: Bool
        switch data.count {
        case 9, 10: hasDimension = false
        case 13, 14, 21: hasDimension = true
        default: return nil
        }

        let start = data.startIndex
        let tagOffset = start + (hasDimension ? 12 : 8)
        let tag = data[tagOffset]
        let suffixLength = LvDBChunkKeyType.suffixLength(for: tag)
        guard data.endIndex - tagOffset - 1 == suffixLength,
              hasDimension || !LvDBChunkKeyType.isJigsaw(tagByte: tag),
              let x = data[start..<(start + 4)].int32,
              let z = data[(start + 4)..<(start + 8)].int32
        else {
            return nil
        }

        let dimension: MCDimension
        if hasDimension {
            guard let raw = data[(start + 8)..<(start + 12)].int32,
                  let parsed = MCDimension(rawValue: raw)
            else {
                return nil
            }

            dimension = parsed
        } else {
            dimension = .overworld
        }

        self.x = x
        self.z = z
        self.dimension = dimension
        self.tag = tag
        self.suffix = data[(tagOffset + 1)...]
    }
}
