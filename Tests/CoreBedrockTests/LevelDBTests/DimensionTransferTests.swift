//
// Created by yechentide on 2026/12/20
//

@testable import CoreBedrock
import Foundation
import Testing

struct DimensionTransferTests {
    @Test(arguments: DimensionTransfer.TransferMode.allCases)
    func transfersJigsawBlueprintsLikeOtherChunkRecords(mode: DimensionTransfer.TransferMode) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dimension-transfer-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }

        let source = try LevelDB(dbPath: root.appendingPathComponent("source").path, createIfMissing: true)
        defer { source.close() }
        let target = try LevelDB(dbPath: root.appendingPathComponent("target").path, createIfMissing: true)
        defer { target.close() }

        let shared = LvDBKey.chunk(-2, 3, .overworld, .jigsawStructureBlueprint(id: 1)).data
        let sourceOnly = LvDBKey.chunk(-2, 3, .overworld, .jigsawStructureBlueprint(id: 2)).data
        let targetOnly = LvDBKey.chunk(-2, 3, .overworld, .jigsawStructureBlueprint(id: 3)).data
        let nether = LvDBKey.chunk(-2, 3, .theNether, .jigsawStructureBlueprint(id: 1)).data
        let incoming = Data([0x01])
        let existing = Data([0x02])
        for key in [shared, sourceOnly, nether] {
            try source.putData(incoming, forKey: key)
        }
        for key in [shared, targetOnly, nether] {
            try target.putData(existing, forKey: key)
        }

        for try await _ in DimensionTransfer.transfer(from: source, to: target, dimension: .overworld, mode: mode) {}

        #expect(try target.data(forKey: shared) == (mode == .skipExisting ? existing : incoming))
        #expect(try target.data(forKey: sourceOnly) == incoming)
        #expect(target.containsKey(targetOnly) == (mode != .override))
        #expect(try target.data(forKey: nether) == existing)
    }
}
