//
// Created by yechentide on 2025/08/23
//

import Foundation
@testable import LevelDBObjC
import Testing

// swiftlint:disable type_body_length

struct LevelDBBridgeIteratorTests {
    @Test(.withTemporaryDatabase)
    func positionsAtFirstKeyWhenSeekToFirst() throws {
        let dbPath = TemporaryDatabaseTrait.Context.dbPath
        let db = try LevelDBBridge(dbPath: dbPath)
        defer { db.close() }
        let iter = try db.newIterator()

        #expect(iter.valid() == false)
        try iter.seekToFirst()
        #expect(iter.valid() == true)
    }

    @Test(.withTemporaryDatabase)
    func positionsAtLastKeyWhenSeekToLast() throws {
        let dbPath = TemporaryDatabaseTrait.Context.dbPath
        let db = try LevelDBBridge(dbPath: dbPath)
        defer { db.close() }
        let iter = try db.newIterator()

        #expect(iter.valid() == false)
        try iter.seekToLast()
        #expect(iter.valid() == true)
    }

    @Test(.withTemporaryDatabase)
    func positionsAtGivenKeyWhenSeek() throws {
        let dbPath = TemporaryDatabaseTrait.Context.dbPath
        let db = try LevelDBBridge(dbPath: dbPath)
        defer { db.close() }
        let iter = try db.newIterator()

        #expect(iter.valid() == false)
        let key = Data("~local_player".utf8)
        try iter.seek(key)
        #expect(iter.valid() == true)
    }

    @Test(.withEmptyDirectory)
    func positionsAtNextGreaterKeyWhenSeekingNonExistentKey() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let keys = ["apple", "banana", "cherry"]
        for key in keys {
            try db.put(Data(key.utf8), Data())
        }

        let iter = try db.newIterator()
        #expect(iter.key() == nil)
        #expect(iter.value() == nil)

        // Seek to an existing key
        let bananaKey = Data("banana".utf8)
        try iter.seek(bananaKey)
        #expect(iter.key() == bananaKey)

        // Seek to a non-existent key ("blueberry") → moves to next greater key ("cherry")
        let blueberryKey = Data("blueberry".utf8)
        let cherryKey = Data("cherry".utf8)
        try iter.seek(blueberryKey)
        #expect(iter.key() == cherryKey)

        // Seek to a key beyond all existing keys → iterator becomes invalid
        let zzzKey = Data("zzz".utf8)
        try iter.seek(zzzKey)
        #expect(iter.valid() == false)
        #expect(iter.key() == nil)
        #expect(iter.value() == nil)
    }

    @Test(.withEmptyDirectory)
    func movesForwardWithNext() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let keys = ["apple", "banana", "cherry"].map { Data($0.utf8) }
        for key in keys {
            try db.put(key, Data())
        }

        let iter = try db.newIterator()

        try iter.seekToFirst()
        #expect(iter.key() == keys[0])
        try iter.next()
        #expect(iter.key() == keys[1])
        try iter.next()
        #expect(iter.key() == keys[2])
        try iter.next()
        #expect(iter.valid() == false)
        #expect(iter.key() == nil)
        #expect(iter.value() == nil)
    }

    @Test(.withEmptyDirectory)
    func movesBackwardWithPrev() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let keys = ["apple", "banana", "cherry"].map { Data($0.utf8) }
        for key in keys {
            try db.put(key, Data())
        }

        let iter = try db.newIterator()

        try iter.seekToLast()
        #expect(iter.key() == keys[2])
        try iter.prev()
        #expect(iter.key() == keys[1])
        try iter.prev()
        #expect(iter.key() == keys[0])
        try iter.prev()
        #expect(iter.valid() == false)
        #expect(iter.key() == nil)
        #expect(iter.value() == nil)
    }

    @Test(.withEmptyDirectory)
    func reportsInvalidWhenExhausted() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let keys = ["apple"].map { Data($0.utf8) }
        for key in keys {
            try db.put(key, Data())
        }

        let iter = try db.newIterator()

        #expect(iter.valid() == false)
        try iter.seekToFirst()
        #expect(iter.valid() == true)
        try iter.next()
        #expect(iter.valid() == false)
        #expect(iter.key() == nil)
        #expect(iter.value() == nil)
    }

    @Test(.withEmptyDirectory)
    func returnsCurrentKey() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let key = Data("apple".utf8)
        try db.put(key, Data())

        let iter = try db.newIterator()

        try iter.seekToFirst()
        #expect(iter.key() == key)
    }

    @Test(.withEmptyDirectory)
    func returnsCurrentValue() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let key = Data("apple".utf8)
        let value = Data("fruit".utf8)
        try db.put(key, value)

        let iter = try db.newIterator()

        try iter.seekToFirst()
        #expect(iter.value() == value)
    }

    @Test(.withEmptyDirectory)
    func iteratesOverAllKeys() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let keys = ["apple", "banana", "cherry"].map { Data($0.utf8) }
        for key in keys {
            try db.put(key, Data())
        }

        let iter = try db.newIterator()

        var collected: [Data] = []
        try iter.seekToFirst()
        while iter.valid() {
            try collected.append(#require(iter.key()))
            try iter.next()
        }

        #expect(collected == keys)
    }

    @Test(.withTemporaryDatabase)
    func reportsDestroyedAfterDestroy() throws {
        let dbPath = TemporaryDatabaseTrait.Context.dbPath
        let db = try LevelDBBridge(dbPath: dbPath)
        defer { db.close() }

        let iter = try db.newIterator()
        #expect(iter.isDestroyed == false)
        iter.destroy()
        #expect(iter.isDestroyed == true)
    }

    @Test(.withTemporaryDatabase)
    func iteratorIsSafeAfterDestroy() throws {
        let dbPath = TemporaryDatabaseTrait.Context.dbPath
        let db = try LevelDBBridge(dbPath: dbPath)
        defer { db.close() }

        let iter = try db.newIterator()
        iter.destroy()
        #expect(iter.valid() == false)
        #expect(iter.key() == nil)
        #expect(iter.value() == nil)
        #expect(throws: NSError.self) { try iter.next() }
        #expect(throws: NSError.self) { try iter.prev() }
        #expect(throws: NSError.self) { try iter.seekToFirst() }
        #expect(throws: NSError.self) { try iter.seekToLast() }
        #expect(throws: NSError.self) { try iter.seek(Data()) }
    }

    @Test(.withTemporaryDatabase)
    func seekThrowsWhenTableFileCannotBeRead() throws {
        let dbPath = TemporaryDatabaseTrait.Context.dbPath
        let db = try LevelDBBridge(dbPath: dbPath)
        defer { db.close() }

        let files = try FileManager.default.contentsOfDirectory(atPath: dbPath)
        let table = try #require(files.first { $0.hasSuffix(".ldb") })
        let tableURL = URL(fileURLWithPath: dbPath).appendingPathComponent(table)
        try FileManager.default.removeItem(at: tableURL)

        let iter = try db.newIterator()
        #expect(throws: NSError.self) { try iter.seekToFirst() }
    }

    @Test(.withEmptyDirectory)
    func remainsValidAfterDbCompaction() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let keys = ["apple", "banana", "cherry"].map { Data($0.utf8) }
        for key in keys {
            try db.put(key, Data())
        }

        let iter = try db.newIterator()

        try iter.seekToFirst()
        #expect(iter.key() == keys[0])

        // Compact the entire database
        try db.compactRange(nil, nil)

        // Iterator should remain valid and point to the same key
        #expect(iter.valid() == true)
        #expect(iter.key() == keys[0])
        try iter.next()
        #expect(iter.key() == keys[1])
    }

    @Test(.withEmptyDirectory)
    func doesNotSeeNewKeysAfterPut() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let iter = try db.newIterator()

        let newKey = Data("newKey".utf8)
        let newValue = Data("newValue".utf8)
        try db.put(newKey, newValue)

        try iter.seek(newKey)
        #expect(iter.valid() == false)
        #expect(db.has(newKey) == true)
    }

    @Test(.withEmptyDirectory)
    func doesNotSeeRemovedKeysAfterDelete() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        let keyToRemove = Data("deleteMe".utf8)
        let value = Data("value".utf8)
        try db.put(keyToRemove, value)

        let iter = try db.newIterator()

        try db.remove(keyToRemove)

        try iter.seek(keyToRemove)
        #expect(iter.valid() == true)
        #expect(iter.key() == keyToRemove)
        #expect(db.has(keyToRemove) == false)
    }

    @Test(.withEmptyDirectory)
    func deregistersFromParentDbOnManualDestroy() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        try db.put(Data("key".utf8), Data("value".utf8))

        let iter1 = try db.newIterator()
        let iter2 = try db.newIterator()

        // Manually destroy iter1
        iter1.destroy()
        #expect(iter1.isDestroyed == true)

        // iter2 should still work normally
        try iter2.seekToFirst()
        #expect(iter2.valid() == true)
        #expect(iter2.isDestroyed == false)
    }

    @Test(.withEmptyDirectory)
    func allowsMultipleDestroyCallsSafely() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)
        defer { db.close() }

        try db.put(Data("key".utf8), Data("value".utf8))

        let iter = try db.newIterator()
        try iter.seekToFirst()

        // First destroy
        iter.destroy()
        #expect(iter.isDestroyed == true)

        // Second destroy should be safe
        iter.destroy()
        #expect(iter.isDestroyed == true)

        // Third destroy should also be safe
        iter.destroy()
        #expect(iter.isDestroyed == true)
    }

    @Test(.withEmptyDirectory)
    func iteratorRemainsDestroyedAfterParentDbClose() throws {
        let directoryPath = EmptyDirectoryTrait.Context.directoryPath
        let db = try LevelDBBridge(dbPath: directoryPath, createIfMissing: true)

        try db.put(Data("key".utf8), Data("value".utf8))

        let iter = try db.newIterator()
        try iter.seekToFirst()
        #expect(iter.isDestroyed == false)

        // Close DB, which destroys the iterator
        db.close()
        #expect(iter.isDestroyed == true)

        // Iterator should remain destroyed
        #expect(iter.valid() == false)
        #expect(iter.key() == nil)
        #expect(iter.value() == nil)
    }
}

// swiftlint:enable type_body_length
