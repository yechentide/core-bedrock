//
// Created by yechentide on 2026/12/25
//

import Foundation

public struct ActorCleanupTargets: OptionSet, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let unreferenced = Self(rawValue: 1 << 0)
    public static let experienceOrbs = Self(rawValue: 1 << 1)
    public static let droppedItems = Self(rawValue: 1 << 2)
    public static let projectiles = Self(rawValue: 1 << 3)
    public static let danglingReferences = Self(rawValue: 1 << 4)
    public static let emptyDigests = Self(rawValue: 1 << 5)

    fileprivate static let typed: Self = [.experienceOrbs, .droppedItems, .projectiles]
}

public struct ActorCleanupReport: Sendable {
    public internal(set) var unreferenced = 0
    public internal(set) var experienceOrbs = 0
    public internal(set) var droppedItems = 0
    public internal(set) var projectiles = 0
    public internal(set) var uniqueActors = 0
    /// Entries pointing to actors already missing before cleanup. Counts occurrences, not unique IDs.
    public internal(set) var danglingReferences = 0
    /// Digest records, not individual IDs. Deleted records do not count as updates.
    public internal(set) var updatedDigests = 0
    public internal(set) var deletedDigests = 0
    public var hasChanges: Bool { self.uniqueActors > 0 || self.updatedDigests > 0 || self.deletedDigests > 0 }
    public internal(set) var unreadableActors = 0
}

public enum ActorCleanupError: Error {
    /// The selected changes exceed the maximum size of the atomic edit. No changes were made.
    case batchTooLarge
}

public extension LevelDB {
    /// Preview or apply the selected cleanup to standard actor and digest keys, across all dimensions.
    /// An actor may match two categories, but is counted only once in `uniqueActors`.
    /// Cleanup that can modify digests uses one atomic batch. Unreferenced-only cleanup retains its
    /// streaming write path and may throw `ActorCleanupPartialFailure` after a confirmed batch.
    @concurrent
    func cleanUpActors(
        targets: ActorCleanupTargets, includeThrownTridents: Bool = false, dryRun: Bool
    ) async throws -> ActorCleanupReport {
        try Task.checkCancellation()
        if targets.isEmpty { return .init() }
        if targets == .unreferenced {
            let count = try await self.removeUnreferencedActors(dryRun: dryRun)
            return .init(unreferenced: count, uniqueActors: count)
        }

        return try self.withMaintenanceLock {
            try Task.checkCancellation()
            let batch = LevelDBWriteBatch()
            let report = try self.planActorCleanup(targets: targets, includeThrownTridents: includeThrownTridents,
                                                   batch: batch)
            try Task.checkCancellation()
            if !dryRun, report.hasChanges { try self.writeBatch(batch) }
            return report
        }
    }
}

private extension LevelDB {
    func planActorCleanup(
        targets: ActorCleanupTargets, includeThrownTridents: Bool, batch: LevelDBWriteBatch
    ) throws -> ActorCleanupReport {
        let iterator = try self.makeIterator()
        defer { iterator.close() }

        var report = ActorCleanupReport()
        let filter = ActorCleanupFilter(targets: targets, includeThrownTridents: includeThrownTridents)
        let removedIDs: Set<UInt64>
        if targets.contains(.unreferenced) {
            let fileManager = FileManager.default
            let workspace = fileManager.temporaryDirectory.appendingPathComponent("actor-cleanup-\(UUID().uuidString)")
            try fileManager.createDirectory(at: workspace, withIntermediateDirectories: false)
            defer { try? fileManager.removeItem(at: workspace) }

            let indexURL = workspace.appendingPathComponent("references.sqlite")
            removedIDs = try ActorCleanupReferenceIndex.withIndex(at: indexURL) { index in
                try Self.collectActorReferences(using: iterator, index: index)
                return try index.withLookup { contains in
                    try Self.planActorRemovals(using: iterator, isReferenced: contains, filter: filter,
                                               batch: batch, report: &report)
                }
            }
        } else if !targets.isDisjoint(with: .typed) {
            removedIDs = try Self.planActorRemovals(using: iterator, isReferenced: { _ in true }, filter: filter,
                                                    batch: batch, report: &report)
        } else {
            removedIDs = []
        }
        // Always validate every digest, even with zero matches, before any batch can be submitted.
        try self.planDigestUpdates(using: iterator, removedIDs: removedIDs, targets: targets,
                                   batch: batch, report: &report)
        return report
    }

    static func planActorRemovals(
        using iterator: any KeyValueStoreIterator, isReferenced: (Data) throws -> Bool, filter: ActorCleanupFilter,
        batch: LevelDBWriteBatch, report: inout ActorCleanupReport
    ) throws -> Set<UInt64> {
        var removedIDs = Set<UInt64>()
        try Self.visitKeys(withPrefix: Self.actorPrefix, using: iterator) { key in
            guard key.count == Self.actorPrefix.count + 8 else { return }

            let id = key.suffix(8)
            let unreferenced = try !isReferenced(id)
            let matchesType = try filter.matchesType(using: iterator, report: &report)
            guard unreferenced || matchesType else { return }

            if unreferenced { report.unreferenced += 1 }
            report.uniqueActors += 1
            if !unreferenced {
                guard let storageKey = id.uint64 else { throw LvDBError.corruption("Invalid actor storage key") }

                removedIDs.insert(storageKey)
            }
            batch.remove(key)
            try Self.checkActorCleanupSize(batch)
        }
        return removedIDs
    }

    func planDigestUpdates(
        using iterator: any KeyValueStoreIterator, removedIDs: Set<UInt64>, targets: ActorCleanupTargets,
        batch: LevelDBWriteBatch, report: inout ActorCleanupReport
    ) throws {
        let lookup = targets.contains(.danglingReferences) ? try self.makeIterator() : nil
        let deleteEmpty = targets.contains(.emptyDigests)
        defer { lookup?.close() }

        try Self.visitKeys(withPrefix: Data("digp".utf8), using: iterator) { key in
            let value = try Self.actorDigestValue(for: key, using: iterator)
            guard value.isEmpty || lookup != nil || !removedIDs.isEmpty else { return }

            let filtered = try Self.filterDigest(value, removedIDs: removedIDs, lookup: lookup, report: &report)
            if deleteEmpty, (filtered ?? value).isEmpty {
                batch.remove(key)
                report.deletedDigests += 1
            } else if let filtered {
                batch.put(key, value: filtered)
                report.updatedDigests += 1
            } else {
                return
            }
            try Self.checkActorCleanupSize(batch)
        }
    }

    /// Nil means unchanged. An empty result means the last reference was removed.
    static func filterDigest(
        _ value: Data, removedIDs: Set<UInt64>, lookup: (any KeyValueStoreIterator)?, report: inout ActorCleanupReport
    ) throws -> Data? {
        var rewritten = Data()
        var firstRemoval = true
        for start in stride(from: value.startIndex, to: value.endIndex, by: 8) {
            try Task.checkCancellation()
            let id = value[start..<(start + 8)]
            guard let integer = id.uint64 else { throw LvDBError.corruption("Invalid actor storage key") }

            var remove = removedIDs.contains(integer)
            if !remove, let lookup {
                let actorKey = Self.actorPrefix + id
                try lookup.move(to: actorKey)
                let key = lookup.currentKey
                if lookup.isValid, key == nil {
                    throw LvDBError.corruption("Cannot read a key while checking actor references")
                }
                if key != actorKey {
                    report.danglingReferences += 1
                    remove = true
                }
            }
            if remove, firstRemoval {
                rewritten.append(value.prefix(start - value.startIndex))
                firstRemoval = false
            } else if !remove, !firstRemoval {
                rewritten.append(id)
            }
        }
        return firstRemoval ? nil : rewritten
    }

    static func checkActorCleanupSize(_ batch: LevelDBWriteBatch) throws {
        guard batch.approximateSize() <= 16 * 1024 * 1024 else { throw ActorCleanupError.batchTooLarge }
    }
}

private struct ActorCleanupFilter {
    let targets: ActorCleanupTargets
    let includeThrownTridents: Bool

    func matchesType(using iterator: any KeyValueStoreIterator, report: inout ActorCleanupReport) throws -> Bool {
        guard !self.targets.isDisjoint(with: .typed) else { return false }
        guard let data = iterator.currentValue else { throw LvDBError.corruption("Cannot read actor record") }

        let identifier: String?
        do {
            identifier = try ActorCleanupIdentifier.read(data)
        } catch {
            report.unreadableActors += 1
            return false
        }
        if identifier == "minecraft:xp_orb", self.targets.contains(.experienceOrbs) {
            report.experienceOrbs += 1
        } else if identifier == "minecraft:item", self.targets.contains(.droppedItems) {
            report.droppedItems += 1
        } else if let identifier, self.targets.contains(.projectiles),
                  self.isProjectile(identifier) {
            report.projectiles += 1
        } else {
            return false
        }
        return true
    }

    private func isProjectile(_ identifier: String) -> Bool {
        Self.projectileIDs.contains(identifier)
            || (self.includeThrownTridents && identifier == "minecraft:thrown_trident")
    }

    private static let projectileIDs: Set = [
        "minecraft:arrow", "minecraft:breeze_wind_charge_projectile", "minecraft:dragon_fireball", "minecraft:egg",
        "minecraft:ender_pearl", "minecraft:fireball", "minecraft:fireworks_rocket", "minecraft:fishing_hook",
        "minecraft:ice_ball", "minecraft:ice_bomb", "minecraft:lingering_potion", "minecraft:llama_spit",
        "minecraft:shulker_bullet", "minecraft:small_fireball", "minecraft:snowball", "minecraft:splash_potion",
        "minecraft:wind_charge_projectile", "minecraft:wither_skull", "minecraft:wither_skull_dangerous",
        "minecraft:xp_bottle",
    ]
}
