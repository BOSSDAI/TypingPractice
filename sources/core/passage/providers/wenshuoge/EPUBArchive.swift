import Compression
import Foundation
import zlib

/// Reads the bounded, single-disk EPUB layout produced by Wenshuoge. No files are
/// extracted to disk. Unsupported ZIP layouts and unbounded data descriptors fail closed.
nonisolated struct EPUBArchive {
    private struct Entry {
        let method: Int
        let bytes: Range<Int>
        let size: Int
        let checksum: Int
    }

    private let data: Data
    private var files: [String: Entry] = [:]

    /// Indexes local headers without decompressing chapters, images or styles.
    ///
    /// - Parameter data: The downloaded EPUB.
    /// - Returns: Nil for unsupported archives, duplicate names or an invalid media type.
    init?(_ data: Data) {
        guard data.startIndex == 0, data.count <= 12_000_000 else {
            return nil
        }
        self.data = data
        var offset = 0
        var expandedSize = 0
        while offset + 30 <= data.count {
            func number(_ field: Int, width: Int = 2) -> Int {
                let start = offset + field
                return data[start..<(start + width)].reversed().reduce(0) { $0 * 256 + Int($1) }
            }
            let signature = number(0, width: 4)
            if signature == 0x0201_4b50 {
                guard text("mimetype") == "application/epub+zip" else {
                    return nil
                }
                return
            }
            guard signature == 0x0403_4b50, number(6) == 0, files.count < 4096 else {
                return nil
            }
            let nameEnd = offset + 30 + number(26)
            let start = nameEnd + number(28)
            let end = start + number(18, width: 4)
            let size = number(22, width: 4)
            expandedSize += size
            guard end <= data.count, expandedSize <= 32_000_000,
                let name = String(data: data[(offset + 30)..<nameEnd], encoding: .utf8),
                files[name] == nil
            else {
                return nil
            }
            files[name] = Entry(
                method: number(8), bytes: start..<end, size: size, checksum: number(14, width: 4))
            offset = end
        }
        return nil
    }

    /// Reads one UTF-8 document after checking its declared length and CRC.
    ///
    /// - Parameter name: Exact file path in the EPUB manifest.
    /// - Returns: Nil for missing, unsupported, oversized or damaged documents.
    func text(_ name: String) -> String? {
        guard let entry = files[name], entry.size > 0, entry.size <= 2_000_000,
            !entry.bytes.isEmpty
        else {
            return nil
        }
        let compressed = data.subdata(in: entry.bytes)
        let decoded: Data
        switch entry.method {
        case 0:
            decoded = compressed
        case 8:
            var buffer = [UInt8](repeating: 0, count: entry.size + 1)
            let count = compressed.withUnsafeBytes { source in
                compression_decode_buffer(
                    &buffer, entry.size + 1,
                    source.bindMemory(to: UInt8.self).baseAddress!, source.count, nil,
                    COMPRESSION_ZLIB)
            }
            guard count == entry.size else {
                return nil
            }
            decoded = Data(buffer.prefix(count))
        default:
            return nil
        }
        let checksum = decoded.withUnsafeBytes {
            crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt($0.count))
        }
        guard decoded.count == entry.size, checksum == entry.checksum else {
            return nil
        }
        return String(data: decoded, encoding: .utf8)
    }
}
