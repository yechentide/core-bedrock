//
// Created by yechentide on 2026/12/20
//

import Foundation
import SQLite3

/// Disposable SQLite index of the opaque eight-byte storage keys in `digp` values.
struct ActorCleanupReferenceIndex {
    private let database: OpaquePointer

    static func withIndex<T>(at url: URL, _ body: (Self) throws -> T) throws -> T {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_PRIVATECACHE
        let status = sqlite3_open_v2(url.path, &handle, flags, nil)
        defer { sqlite3_close(handle) }
        guard status == SQLITE_OK, let handle else {
            throw LvDBError.ioError("Cannot open actor reference index (SQLite \(status))")
        }

        let index = Self(database: handle)
        try index.execute("""
        PRAGMA cache_size = -2048;
        PRAGMA mmap_size = 0;
        CREATE TABLE refs (id BLOB PRIMARY KEY) WITHOUT ROWID;
        """)
        return try body(index)
    }

    func populate(_ scan: (_ insert: (UnsafeRawBufferPointer, Int) throws -> Void) throws -> Void) throws {
        try self.execute("BEGIN")
        try self.withStatement("INSERT OR IGNORE INTO refs (id) VALUES (?1)") { statement in
            var insertCount = 0
            try scan { bytes, offset in
                let address = bytes.baseAddress?.advanced(by: offset)
                guard try self.step(statement, id: address) == SQLITE_DONE else {
                    throw self.failure("insert reference")
                }

                insertCount += 1
                if insertCount == 4096 {
                    try self.execute("COMMIT; BEGIN")
                    insertCount = 0
                }
            }
        }
        try self.execute("COMMIT")
    }

    func withLookup<T>(_ body: (_ contains: (Data) throws -> Bool) throws -> T) throws -> T {
        try self.withStatement("SELECT 1 FROM refs WHERE id = ?1") { statement in
            try body { id in
                try id.withUnsafeBytes { bytes in
                    try self.step(statement, id: bytes.baseAddress) == SQLITE_ROW
                }
            }
        }
    }

    private func withStatement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(self.database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw self.failure("prepare statement")
        }

        return try body(statement)
    }

    private func step(_ statement: OpaquePointer, id: UnsafeRawPointer?) throws -> Int32 {
        // The buffer remains valid until reset and clear_bindings, before returning to the caller.
        defer {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
        }
        guard sqlite3_bind_blob(statement, 1, id, 8, nil) == SQLITE_OK else {
            throw self.failure("bind storage key")
        }

        let result = sqlite3_step(statement)
        guard result == SQLITE_ROW || result == SQLITE_DONE else {
            throw self.failure("read or write index")
        }

        return result
    }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(self.database, sql, nil, nil, nil) == SQLITE_OK else {
            throw self.failure("update index")
        }
    }

    private func failure(_ operation: String) -> LvDBError {
        .ioError("Cannot \(operation) in actor cleanup: \(String(cString: sqlite3_errmsg(self.database)))")
    }
}
