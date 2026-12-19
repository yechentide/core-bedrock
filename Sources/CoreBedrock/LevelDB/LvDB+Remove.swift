//
// Created by yechentide on 2025/04/20
//

import Foundation

private struct ChunkCoordKey: Hashable {
    let x: Int32
    let z: Int32
}

private struct ChunkDeletionStatistics {
    var seenChunkCoords: Set<ChunkCoordKey> = []
    var processedChunkCoords: Set<ChunkCoordKey> = []
    var scannedKeyCount: UInt64 = 0
    var processedKeyCount: UInt64 = 0

    var scannedChunkCount: Int {
        self.seenChunkCoords.count
    }

    var processedChunkCount: Int {
        self.processedChunkCoords.count
    }
}

public extension KeyValueStore {
    // MARK: - deleteAllChunks

    func deleteAllChunks(in dimension: MCDimension) -> AsyncThrowingStream<ChunkDeletionEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<ChunkDeletionEvent, any Error>.makeStream()
        let store = self
        let task = Task {
            do {
                continuation.yield(ChunkDeletionEvent.progress(.init()))
                try store.deleteAllChunks(in: dimension) { event in
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            task.cancel()
        }
        return stream
    }

    func deleteChunks(
        in dimension: MCDimension,
        matching shouldDelete: @escaping @Sendable (Int32, Int32) -> Bool
    ) -> AsyncThrowingStream<ChunkDeletionEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<ChunkDeletionEvent, any Error>.makeStream()
        let store = self
        let task = Task {
            do {
                continuation.yield(ChunkDeletionEvent.progress(.init()))
                try store.deleteChunks(
                    in: dimension,
                    matching: shouldDelete
                ) { event in
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            task.cancel()
        }
        return stream
    }

    // swiftlint:disable function_body_length
    private func deleteAllChunks(
        in dimension: MCDimension, reportEvent: @escaping @Sendable (ChunkDeletionEvent) -> Void
    ) throws {
        try self.deleteChunks(
            in: dimension,
            matching: { _, _ in true },
            reportEvent: reportEvent
        )
    }

    private func deleteChunks(
        in dimension: MCDimension,
        matching shouldDelete: @Sendable (Int32, Int32) -> Bool,
        reportEvent: @escaping @Sendable (ChunkDeletionEvent) -> Void
    ) throws {
        var statistics = ChunkDeletionStatistics()
        let batch = LevelDBWriteBatch()

        let iter = try self.makeIterator()
        defer {
            iter.close()
        }

        try iter.moveToFirst()
        while iter.isValid {
            try Task.checkCancellation()
            guard let key = iter.currentKey else {
                break
            }

            statistics.scannedKeyCount += 1

            autoreleasepool { [batch, iter] in
                if let chunkKey = LvDBChunkKey(data: key),
                   chunkKey.dimension == dimension,
                   shouldDelete(chunkKey.x, chunkKey.z) {
                    let chunkX = chunkKey.x
                    let chunkZ = chunkKey.z
                    let coord = ChunkCoordKey(x: chunkX, z: chunkZ)
                    batch.remove(key)
                    statistics.seenChunkCoords.insert(coord)
                    statistics.processedChunkCoords.insert(coord)
                    statistics.processedKeyCount += 1
                }
                let lvdbKey = LvDBKey.parse(data: key)
                if case let LvDBKey.digp(chunkX, chunkZ, d) = lvdbKey,
                   d == dimension,
                   shouldDelete(chunkX, chunkZ) {
                    let coord = ChunkCoordKey(x: chunkX, z: chunkZ)
                    statistics.seenChunkCoords.insert(coord)
                    statistics.processedChunkCoords.insert(coord)
                    let counts = self.removeDigpAndActorKeys(
                        digpKey: key, digpData: iter.currentValue, batch: batch
                    )
                    statistics.processedKeyCount += counts.processed
                }
            }

            try Task.checkCancellation()
            try iter.moveToNext()
            try autoreleasepool {
                if batch.approximateSize() > 20000 {
                    try self.writeBatch(batch)
                    batch.clear()
                }
            }

            if self.shouldEmitChunkDeletionProgress(for: statistics.scannedKeyCount) {
                self.emit(statistics: statistics, reportEvent: reportEvent)
            }
        }
        if batch.approximateSize() > 0 {
            try self.writeBatch(batch)
            batch.clear()
        }

        self.emit(statistics: statistics, reportEvent: reportEvent)
    }

    // swiftlint:enable function_body_length

    // MARK: - deleteChunksWithinRange

    func deleteChunksWithinRange(
        in dimension: MCDimension,
        fromChunkX startX: Int32, fromChunkZ startZ: Int32,
        toChunkX endX: Int32, toChunkZ endZ: Int32
    ) -> AsyncThrowingStream<ChunkDeletionEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<ChunkDeletionEvent, any Error>.makeStream()
        let store = self
        let task = Task {
            do {
                continuation.yield(ChunkDeletionEvent.progress(.init()))
                try store.deleteChunksWithinRange(
                    in: dimension,
                    fromChunkX: startX, fromChunkZ: startZ,
                    toChunkX: endX, toChunkZ: endZ
                ) { event in
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            task.cancel()
        }
        return stream
    }

    // swiftlint:disable function_parameter_count
    private func deleteChunksWithinRange(
        in dimension: MCDimension,
        fromChunkX startX: Int32, fromChunkZ startZ: Int32,
        toChunkX endX: Int32, toChunkZ endZ: Int32,
        reportEvent: @escaping @Sendable (ChunkDeletionEvent) -> Void
    ) throws {
        var statistics = ChunkDeletionStatistics()
        let xRange = min(startX, endX)...max(startX, endX)
        let zRange = min(startZ, endZ)...max(startZ, endZ)
        let batch = LevelDBWriteBatch()

        for x in xRange {
            try Task.checkCancellation()
            for z in zRange {
                let coord = ChunkCoordKey(x: x, z: z)
                statistics.seenChunkCoords.insert(coord)

                let counts = try autoreleasepool {
                    try self.removeChunk(x: x, z: z, dimension: dimension, batch: batch)
                }
                statistics.scannedKeyCount += counts.scanned
                statistics.processedKeyCount += counts.processed
                if counts.scanned > 0 {
                    statistics.processedChunkCoords.insert(coord)
                }

                if batch.approximateSize() > 20000 {
                    try Task.checkCancellation()
                    try self.writeBatch(batch)
                    batch.clear()
                }

                if self.shouldEmitChunkDeletionProgress(for: UInt64(statistics.scannedKeyCount)) {
                    self.emit(statistics: statistics, reportEvent: reportEvent)
                }
            }
            try Task.checkCancellation()
            try self.writeBatch(batch)
            batch.clear()
        }

        self.emit(statistics: statistics, reportEvent: reportEvent)
    }

    // swiftlint:enable function_parameter_count

    // MARK: - deleteChunksOutsideRange

    func deleteChunksOutsideRange(
        in dimension: MCDimension,
        fromChunkX startX: Int32, fromChunkZ startZ: Int32,
        toChunkX endX: Int32, toChunkZ endZ: Int32
    ) -> AsyncThrowingStream<ChunkDeletionEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<ChunkDeletionEvent, any Error>.makeStream()
        let store = self
        let task = Task {
            do {
                continuation.yield(ChunkDeletionEvent.progress(.init()))
                try store.deleteChunksOutsideRange(
                    in: dimension,
                    fromChunkX: startX, fromChunkZ: startZ,
                    toChunkX: endX, toChunkZ: endZ
                ) { event in
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            task.cancel()
        }
        return stream
    }

    // swiftlint:disable function_parameter_count
    private func deleteChunksOutsideRange(
        in dimension: MCDimension,
        fromChunkX startX: Int32, fromChunkZ startZ: Int32,
        toChunkX endX: Int32, toChunkZ endZ: Int32,
        reportEvent: @escaping @Sendable (ChunkDeletionEvent) -> Void
    ) throws {
        var statistics = ChunkDeletionStatistics()
        let xRange = min(startX, endX)...max(startX, endX)
        let zRange = min(startZ, endZ)...max(startZ, endZ)
        let iter = try self.makeIterator()
        let batch = LevelDBWriteBatch()
        defer { iter.close() }

        try iter.moveToFirst()
        while iter.isValid {
            try Task.checkCancellation()
            guard let key = iter.currentKey else { break }

            statistics.scannedKeyCount += 1

            if let chunkKey = LvDBChunkKey(data: key),
               chunkKey.dimension == dimension,
               !xRange.contains(chunkKey.x) || !zRange.contains(chunkKey.z) {
                let cx = chunkKey.x
                let cz = chunkKey.z
                let coord = ChunkCoordKey(x: cx, z: cz)
                batch.remove(key)
                statistics.seenChunkCoords.insert(coord)
                statistics.processedChunkCoords.insert(coord)
                statistics.processedKeyCount += 1
            }
            let lvdbKey = LvDBKey.parse(data: key)
            if case let LvDBKey.digp(cx, cz, d) = lvdbKey,
               d == dimension, !xRange.contains(cx) || !zRange.contains(cz) {
                let coord = ChunkCoordKey(x: cx, z: cz)
                statistics.seenChunkCoords.insert(coord)
                statistics.processedChunkCoords.insert(coord)
                let counts = self.removeDigpAndActorKeys(
                    digpKey: key, digpData: iter.currentValue, batch: batch
                )
                statistics.processedKeyCount += counts.processed
            }

            try Task.checkCancellation()
            try iter.moveToNext()
            if batch.approximateSize() > 20000 {
                try self.writeBatch(batch)
                batch.clear()
            }

            if self.shouldEmitChunkDeletionProgress(for: statistics.scannedKeyCount) {
                self.emit(statistics: statistics, reportEvent: reportEvent)
            }
        }
        if batch.approximateSize() > 0 {
            try self.writeBatch(batch)
            batch.clear()
        }

        self.emit(statistics: statistics, reportEvent: reportEvent)
    }

    // swiftlint:enable function_parameter_count

    // MARK: - Helpers

    @discardableResult
    private func removeChunk(
        x: Int32, z: Int32, dimension: MCDimension, batch: any KeyValueWriteBatch
    ) throws -> (scanned: UInt64, processed: UInt64) {
        var scanned: UInt64 = 0
        var processed: UInt64 = 0
        for key in try self.getChunkKeys(x: x, z: z, dimension: dimension) {
            scanned += 1
            batch.remove(key)
            processed += 1
        }
        let keyPrefix = LvDBKeyFactory.makeBaseChunkKey(x: x, z: z, dimension: dimension)
        let digpKey = Data("digp".utf8) + keyPrefix
        let actorCounts = self.removeDigpAndActorKeys(
            digpKey: digpKey, digpData: try? data(forKey: digpKey), batch: batch
        )
        return (scanned + actorCounts.scanned, processed + actorCounts.processed)
    }

    @discardableResult
    private func removeDigpAndActorKeys(
        digpKey: Data, digpData: Data?, batch: any KeyValueWriteBatch
    ) -> (scanned: UInt64, processed: UInt64) {
        guard let digpData else {
            return (0, 0)
        }

        var scanned: UInt64 = 1 // digp key itself
        var processed: UInt64 = 1 // digp key itself
        batch.remove(digpKey)

        // A corrupt or empty actor list must not leave the chunk's pointer
        // behind. Only derive actor keys when the payload is structurally valid.
        guard !digpData.isEmpty, digpData.count % 8 == 0 else {
            return (scanned, processed)
        }

        for i in 0..<digpData.count / 8 {
            let actorprefixKey = Data("actorprefix".utf8) + digpData[i * 8...i * 8 + 7]
            batch.remove(actorprefixKey)
            scanned += 1
            processed += 1
        }
        return (scanned: scanned, processed: processed)
    }

    private func shouldEmitChunkDeletionProgress(for count: UInt64) -> Bool {
        count == 1 || count.isMultiple(of: 512)
    }

    private func emit(statistics: ChunkDeletionStatistics, reportEvent: (ChunkDeletionEvent) -> Void) {
        let progress = ChunkDeletionProgress(
            scannedChunkCount: statistics.scannedChunkCount,
            processedChunkCount: statistics.processedChunkCount,
            scannedKeyCount: statistics.scannedKeyCount,
            processedKeyCount: statistics.processedKeyCount
        )
        reportEvent(ChunkDeletionEvent.progress(progress))
    }
}
