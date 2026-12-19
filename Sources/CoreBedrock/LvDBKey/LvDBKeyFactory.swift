//
// Created by yechentide on 2025/04/19
//

public import Foundation

public enum LvDBKeyFactory {
    public static func makeBaseChunkKey(x: Int32, z: Int32, dimension: MCDimension) -> Data {
        var data = x.data + z.data
        if dimension != .overworld {
            data += dimension.rawValue.data
        }
        return data
    }

    /// `base` is the 8-byte coordinate prefix, optionally followed by the 4-byte dimension.
    public static func makeChunkKey(base: Data, type: LvDBChunkKeyType) -> Data {
        var data = base
        if case .jigsawStructureBlueprint = type, base.count == 8 {
            data += MCDimension.overworld.rawValue.data
        }
        data.append(type.tagByte)
        if let suffix = type.suffixData { data += suffix }
        return data
    }

    public static func makeChunkKey(x: Int32, z: Int32, dimension: MCDimension, type: LvDBChunkKeyType) -> Data {
        let base = self.makeBaseChunkKey(x: x, z: z, dimension: dimension)
        return self.makeChunkKey(base: base, type: type)
    }

    public static func makeDigpKey(base: Data) -> Data {
        Data("digp".utf8) + base
    }

    public static func makeDigpKey(x: Int32, z: Int32, dimension: MCDimension) -> Data {
        let base = self.makeBaseChunkKey(x: x, z: z, dimension: dimension)
        return self.makeDigpKey(base: base)
    }

    public static func makeActorKey(id: Data) -> Data {
        Data("actorprefix".utf8) + id
    }

    public static func makeMapKey(id: Int64) -> Data {
        Data("map_".utf8) + id.data
    }
}
