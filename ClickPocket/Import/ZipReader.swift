import Foundation

/// Reads named files out of a ZIP archive, for .stemstudio files. Only what the format allows
/// (stemstudio-file-format.md): stored entries (no compression), ZIP64 permitted. Archives are
/// untrusted, so it refuses encryption, links, duplicate or unsafe names, and sizes past the
/// limits, and it never extracts anything: it hands back the bytes of the entries asked for.
struct ZipReader {
    enum Failure: LocalizedError {
        case notZip, unsupported(String), unsafe(String), tooLarge(String)

        var errorDescription: String? {
            switch self {
            case .notZip: "That isn't a Stem Studio file (it isn't a ZIP archive)."
            case .unsupported(let what): "That Stem Studio file uses something this app can't read: \(what)."
            case .unsafe(let what): "That Stem Studio file looks damaged or unsafe: \(what)."
            case .tooLarge(let name): "\(name) in that Stem Studio file is too large."
            }
        }
    }

    struct Entry {
        let name: String
        let size: Int
        let localOffset: Int
    }

    static let maxEntries = 10_000

    private let data: Data
    private(set) var entries: [String: Entry] = [:]

    init(url: URL) throws {
        try self.init(data: Data(contentsOf: url, options: .mappedIfSafe))
    }

    init(data: Data) throws {
        self.data = data
        try readDirectory()
    }

    /// An entry's bytes, or nil if the archive hasn't got it.
    func read(_ name: String, limit: Int) throws -> Data? {
        guard let e = entries[name] else { return nil }
        guard e.size <= limit else { throw Failure.tooLarge(name) }
        let o = e.localOffset
        guard try u32(o) == 0x0403_4b50 else { throw Failure.unsafe("a bad entry header") }
        let start = o + 30 + Int(try u16(o + 26)) + Int(try u16(o + 28))
        guard start >= 0, start + e.size <= data.count else { throw Failure.unsafe("an entry past the end") }
        return data.subdata(in: data.startIndex + start ..< data.startIndex + start + e.size)
    }

    private mutating func readDirectory() throws {
        // The end of central directory record: in the last 64 KB (its comment is at most that).
        guard data.count >= 22 else { throw Failure.notZip }
        var eocd = -1
        var i = data.count - 22
        let floor = max(0, data.count - 22 - 65_535)
        while i >= floor {
            if try u32(i) == 0x0605_4b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw Failure.notZip }
        var count = Int(try u16(eocd + 10))
        var dirSize = Int(try u32(eocd + 12))
        var dirOffset = Int(try u32(eocd + 16))
        if count == 0xFFFF || dirSize == 0xFFFF_FFFF || dirOffset == 0xFFFF_FFFF {
            // ZIP64: a locator just before, pointing at the ZIP64 record.
            let loc = eocd - 20
            guard loc >= 0, try u32(loc) == 0x0706_4b50 else { throw Failure.unsafe("a missing ZIP64 record") }
            let z = try int(u64(loc + 8))
            guard try u32(z) == 0x0606_4b50 else { throw Failure.unsafe("a bad ZIP64 record") }
            count = try int(u64(z + 32))
            dirSize = try int(u64(z + 40))
            dirOffset = try int(u64(z + 48))
        }
        guard count <= Self.maxEntries else { throw Failure.tooLarge("The file list") }
        guard dirOffset >= 0, dirSize >= 0, dirOffset + dirSize <= data.count else { throw Failure.unsafe("a directory past the end") }

        var p = dirOffset
        for _ in 0..<count {
            guard try u32(p) == 0x0201_4b50 else { throw Failure.unsafe("a bad directory entry") }
            let flags = try u16(p + 8)
            let method = try u16(p + 10)
            var compressed = Int(try u32(p + 20))
            var size = Int(try u32(p + 24))
            let nameLength = Int(try u16(p + 28))
            let extraLength = Int(try u16(p + 30))
            let commentLength = Int(try u16(p + 32))
            let attributes = try u32(p + 38)
            var offset = Int(try u32(p + 42))
            let nameStart = p + 46
            guard nameStart + nameLength + extraLength <= data.count else { throw Failure.unsafe("a directory past the end") }
            let nameBytes = data.subdata(in: data.startIndex + nameStart ..< data.startIndex + nameStart + nameLength)
            guard let name = String(data: nameBytes, encoding: .utf8) else { throw Failure.unsafe("a name that isn't text") }

            // ZIP64 sizes and offset, in that order, for the fields that overflowed.
            var x = nameStart + nameLength
            let extraEnd = x + extraLength
            while x + 4 <= extraEnd {
                let id = try u16(x), length = Int(try u16(x + 2))
                if id == 0x0001 {
                    var f = x + 4
                    if size == 0xFFFF_FFFF { size = try int(u64(f)); f += 8 }
                    if compressed == 0xFFFF_FFFF { compressed = try int(u64(f)); f += 8 }
                    if offset == 0xFFFF_FFFF { offset = try int(u64(f)); f += 8 }
                }
                x += 4 + length
            }

            guard flags & 1 == 0 else { throw Failure.unsupported("encryption") }
            guard method == 0 else { throw Failure.unsupported("compression") }
            guard compressed == size else { throw Failure.unsafe("an entry whose sizes disagree") }
            guard (attributes >> 16) & 0xF000 != 0xA000 else { throw Failure.unsafe("a link") }
            guard Self.isSafe(name) else { throw Failure.unsafe("the path \(name)") }
            guard entries[name] == nil else { throw Failure.unsafe("a duplicate entry") }
            guard offset >= 0, offset < data.count else { throw Failure.unsafe("an entry past the end") }
            entries[name] = Entry(name: name, size: size, localOffset: offset)
            p = nameStart + nameLength + extraLength + commentLength
        }
    }

    /// Relative, no "..", no backslashes or drive letters.
    static func isSafe(_ name: String) -> Bool {
        guard !name.isEmpty, !name.hasPrefix("/"), !name.contains("\\"), !name.contains(":"), !name.contains("\0") else { return false }
        return !name.split(separator: "/", omittingEmptySubsequences: false).contains("..")
    }

    private func bytes(_ at: Int, _ n: Int) throws -> UInt64 {
        guard at >= 0, at + n <= data.count else { throw Failure.unsafe("a record past the end") }
        var v: UInt64 = 0
        for k in (0..<n).reversed() { v = v << 8 | UInt64(data[data.startIndex + at + k]) }
        return v
    }

    private func u16(_ at: Int) throws -> UInt16 { UInt16(try bytes(at, 2)) }
    private func u32(_ at: Int) throws -> UInt32 { UInt32(try bytes(at, 4)) }
    private func u64(_ at: Int) throws -> UInt64 { try bytes(at, 8) }
    private func int(_ v: UInt64) throws -> Int {
        guard v < UInt64(Int.max / 2) else { throw Failure.unsafe("a size out of range") }
        return Int(v)
    }
}
