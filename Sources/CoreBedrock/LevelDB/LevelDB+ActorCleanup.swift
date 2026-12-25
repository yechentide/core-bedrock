//
// Created by yechentide on 2026/12/19
//

import Foundation

/// A cleanup that stopped after at least one deletion batch succeeded.
public struct ActorCleanupPartialFailure: Error {
    public let deletedCount: Int
    public let underlyingError: any Error
}

public extension LevelDB {
    /// Removes standard `actorprefix` records whose storage keys appear in no `digp` in this database.
    /// Invalid digests, failed scans, or cancellation before the first write leave the database unchanged.
    /// If a later batch fails or is cancelled, throws `ActorCleanupPartialFailure` with the confirmed deletion count.
    /// - Parameter dryRun: Counts candidates without changing the database when `true`.
    /// - Returns: The number of actors removed, or the number of candidates in a dry run.
    @concurrent
    func removeUnreferencedActors(dryRun: Bool = false) async throws -> Int {
        try Task.checkCancellation()
        let fileManager = FileManager.default
        let workspace = fileManager.temporaryDirectory.appendingPathComponent("actor-cleanup-\(UUID().uuidString)")
        try fileManager.createDirectory(at: workspace, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: workspace) }

        let indexURL = workspace.appendingPathComponent("references.sqlite")
        let candidateURL = dryRun ? nil : workspace.appendingPathComponent("candidates")
        return try self.withMaintenanceLock {
            try Task.checkCancellation()
            let count = try ActorCleanupReferenceIndex.withIndex(at: indexURL) { index in
                let iterator = try self.makeIterator()
                defer { iterator.close() }

                try Self.collectActorReferences(using: iterator, index: index)
                return try Self.collectActorCleanupCandidates(using: iterator, index: index, output: candidateURL)
            }
            try Task.checkCancellation()
            guard let candidateURL, count > 0 else { return count }

            return try Self.deleteActorCleanupCandidates(at: candidateURL, count: count, write: self.writeBatch)
        }
    }
}

extension LevelDB {
    static var actorPrefix: Data { Data("actorprefix".utf8) }
    /// 12,000 deletes at 21 bytes per record, plus the LevelDB batch header, fit within 256 KiB.
    private static var actorCleanupBatchCount: Int { 12000 }

    static func collectActorReferences(
        using iterator: any KeyValueStoreIterator, index: ActorCleanupReferenceIndex
    ) throws {
        try index.populate { insert in
            try Self.visitKeys(withPrefix: Data("digp".utf8), using: iterator) { key in
                // Scan raw keys so a dimension outside MCDimension still protects its actors.
                let value = try Self.actorDigestValue(for: key, using: iterator)

                try value.withUnsafeBytes { bytes in
                    for offset in stride(from: 0, to: bytes.count, by: 8) {
                        try Task.checkCancellation()
                        try insert(bytes, offset)
                    }
                }
            }
        }
    }

    private static func collectActorCleanupCandidates(
        using iterator: any KeyValueStoreIterator, index: ActorCleanupReferenceIndex, output: URL?
    ) throws -> Int {
        var spool: FileHandle?
        if let output {
            try Data().write(to: output, options: .withoutOverwriting)
            spool = try FileHandle(forWritingTo: output)
        }
        defer { try? spool?.close() }

        var buffer = Data()
        var count = 0
        let prefix = Self.actorPrefix
        try index.withLookup { contains in
            try Self.visitKeys(withPrefix: prefix, using: iterator) { key in
                guard key.count == prefix.count + 8 else { return }

                let id = key.suffix(8)
                guard try !contains(id) else { return }

                count += 1
                if let spool {
                    buffer.append(id)
                    if buffer.count == 32 * 1024 {
                        try spool.write(contentsOf: buffer)
                        buffer.removeAll(keepingCapacity: true)
                    }
                }
            }
        }
        if let spool {
            try spool.write(contentsOf: buffer)
            try spool.close()
        }
        spool = nil
        return count
    }

    /// Applies already validated candidates. A failed batch is not included in the confirmed count.
    static func deleteActorCleanupCandidates(
        at url: URL, count: Int, write: (LevelDBWriteBatch) throws -> Void
    ) throws -> Int {
        let spool = try FileHandle(forReadingFrom: url)
        defer { try? spool.close() }

        let size = try spool.seekToEnd()
        guard size.isMultiple(of: 8), size / 8 == UInt64(count) else {
            throw LvDBError.corruption("Incomplete actor cleanup candidate file")
        }

        try spool.seek(toOffset: 0)

        var deleted = 0
        let prefix = Self.actorPrefix
        do {
            while deleted < count {
                try Task.checkCancellation()
                let batchCount = min(count - deleted, Self.actorCleanupBatchCount)
                let ids = try Self.readActorCleanupIDs(from: spool, byteCount: batchCount * 8)
                let batch = LevelDBWriteBatch()
                for start in stride(from: 0, to: ids.count, by: 256 * 8) {
                    try Task.checkCancellation()
                    autoreleasepool {
                        let end = min(start + 256 * 8, ids.count)
                        for offset in stride(from: start, to: end, by: 8) {
                            batch.remove(prefix + ids[offset..<(offset + 8)])
                        }
                    }
                }
                try Task.checkCancellation()
                try write(batch)
                deleted += batchCount
            }
        } catch where deleted > 0 {
            throw ActorCleanupPartialFailure(deletedCount: deleted, underlyingError: error)
        }
        return deleted
    }

    private static func readActorCleanupIDs(from spool: FileHandle, byteCount: Int) throws -> Data {
        var data = Data()
        while data.count < byteCount {
            guard let block = try spool.read(upToCount: byteCount - data.count), !block.isEmpty else {
                throw LvDBError.ioError("Cannot read actor cleanup candidate file")
            }

            data.append(block)
        }
        return data
    }

    static func actorDigestValue(for key: Data, using iterator: any KeyValueStoreIterator) throws -> Data {
        guard key.count == 12 || key.count == 16,
              let value = iterator.currentValue, value.count.isMultiple(of: 8) else {
            throw LvDBError.corruption("Cannot read actor digest: \(key.hexString)")
        }

        return value
    }

    static func visitKeys(
        withPrefix prefix: Data, using iterator: any KeyValueStoreIterator, visit: (Data) throws -> Void
    ) throws {
        try iterator.move(to: prefix)
        var more = true
        while more {
            more = try autoreleasepool {
                for _ in 0..<256 {
                    try Task.checkCancellation()
                    guard iterator.isValid else { return false }
                    guard let key = iterator.currentKey else {
                        throw LvDBError.corruption("Cannot read a key while scanning \(prefix.hexString)")
                    }
                    guard key.starts(with: prefix) else { return false }

                    try visit(key)
                    try iterator.moveToNext()
                }
                return true
            }
        }
    }
}
