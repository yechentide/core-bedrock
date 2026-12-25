//
// Created by yechentide on 2026/12/25
//

import Foundation

/// Reads only root identifiers. Skip other tag payloads without building the NBT tree.
struct ActorCleanupIdentifier {
    private let reader: CBBinaryReader
    private var tagsLeft = 100_000

    static func read(_ data: Data) throws -> String? {
        var parser = Self(reader: CBBinaryReader(data: data))
        return try parser.readRoot()
    }

    private mutating func readRoot() throws -> String? {
        guard try self.reader.readTagType() == .compound else { throw Self.malformed }

        try self.reader.skipNBTString()
        var identifier: String?
        var legacyID: String?
        while true {
            let type = try self.reader.readTagType()
            if type == .end { break }
            let name = try self.reader.readNBTString()
            if type == .string, name == "identifier", identifier == nil {
                identifier = try self.reader.readNBTString()
            } else if type == .string, name == "id", legacyID == nil {
                legacyID = try self.reader.readNBTString()
            } else {
                try self.skip(type, depth: 1)
            }
        }
        guard self.reader.remainingByteCount == 0 else { throw Self.malformed }

        return identifier ?? legacyID
    }

    private static var malformed: LvDBError { .corruption("Invalid actor NBT") }

    private func length() throws -> Int {
        let count = try Int(self.reader.readInt32())
        guard count >= 0 else { throw Self.malformed }

        return count
    }

    // swiftlint:disable:next cyclomatic_complexity
    private mutating func skip(_ type: TagType, depth: Int) throws {
        self.tagsLeft -= 1
        guard depth < 64, self.tagsLeft >= 0 else { throw Self.malformed }

        switch type {
        case .byte: try self.reader.skip(1)
        case .short: try self.reader.skip(2)
        case .int, .float: try self.reader.skip(4)
        case .long, .double: try self.reader.skip(8)
        case .string: try self.reader.skipNBTString()
        case .byteArray: try self.reader.skip(self.length())
        case .intArray: try self.reader.skip(self.length() * 4)
        case .longArray: try self.reader.skip(self.length() * 8)
        case .list:
            let element = try self.reader.readTagType()
            let count = try self.length()
            guard count <= self.tagsLeft else { throw Self.malformed }

            for _ in 0..<count { try self.skip(element, depth: depth + 1) }
        case .compound:
            while true {
                let child = try self.reader.readTagType()
                if child == .end { break }
                try self.reader.skipNBTString()
                try self.skip(child, depth: depth + 1)
            }
        default: throw Self.malformed
        }
    }
}
