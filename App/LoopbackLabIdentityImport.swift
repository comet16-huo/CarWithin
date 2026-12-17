import Foundation
import Compression

/// Loopback lab: import an MFi identity the user already has, either as the
/// three files (certificate.p7b / leaf.cer / private.x963) or inside an IPA
/// the user picks (e.g. the official CarWithin release, which bundles them).
/// Files are validated by AccessoryIdentityStore and kept in the Keychain;
/// staging copies are removed by the store after import.
enum LoopbackLabIdentityImport {
    private static let wanted: Set<String> = ["certificate.p7b", "leaf.cer", "private.x963"]

    static func importIdentity(from urls: [URL]) throws -> AccessoryIdentity {
        var found: [String: Data] = [:]
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let name = url.lastPathComponent.lowercased()
            if wanted.contains(name) {
                found[name] = try Data(contentsOf: url)
            } else {
                let data = try Data(contentsOf: url)
                for (entry, contents) in try unzipEntries(data) where wanted.contains(entry) {
                    found[entry] = contents
                }
            }
        }
        guard wanted.isSubset(of: Set(found.keys)) else {
            throw LabImportError.missingFiles(wanted.subtracting(found.keys).sorted().joined(separator: ", "))
        }
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw LabImportError.documentsUnavailable
        }
        let directory = documents.appendingPathComponent("IdentityImport", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, data) in found {
            try data.write(to: directory.appendingPathComponent(name), options: .atomic)
        }
        return try AccessoryIdentityStore.importFromDocuments()
    }

    private enum LabImportError: LocalizedError {
        case missingFiles(String)
        case documentsUnavailable
        case invalidArchive
        var errorDescription: String? {
            switch self {
            case .missingFiles(let names): return "所选文件里缺少身份文件：\(names)"
            case .documentsUnavailable: return "App 的 Documents 目录不可用"
            case .invalidArchive: return "无法读取所选 IPA/ZIP 文件"
            }
        }
    }

    /// Minimal ZIP reader: central directory + stored/deflate entries.
    private static func unzipEntries(_ data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        func u16(_ offset: Int) -> Int { Int(bytes[offset]) | Int(bytes[offset + 1]) << 8 }
        func u32(_ offset: Int) -> Int {
            Int(bytes[offset]) | Int(bytes[offset + 1]) << 8 | Int(bytes[offset + 2]) << 16 | Int(bytes[offset + 3]) << 24
        }
        guard bytes.count > 22 else { throw LabImportError.invalidArchive }
        var eocd: Int?
        var probe = bytes.count - 22
        while probe >= 0 {
            if u32(probe) == 0x06054b50 { eocd = probe; break }
            probe -= 1
        }
        guard let eocd else { throw LabImportError.invalidArchive }
        let count = u16(eocd + 10)
        var offset = u32(eocd + 16)
        var result: [String: Data] = [:]
        for _ in 0..<count {
            guard offset + 46 <= bytes.count, u32(offset) == 0x02014b50 else { throw LabImportError.invalidArchive }
            let method = u16(offset + 10)
            let compressedSize = u32(offset + 20)
            let uncompressedSize = u32(offset + 24)
            let nameLength = u16(offset + 28)
            let extraLength = u16(offset + 30)
            let commentLength = u16(offset + 32)
            let localOffset = u32(offset + 42)
            let nameStart = offset + 46
            guard nameStart + nameLength <= bytes.count else { throw LabImportError.invalidArchive }
            let name = String(decoding: bytes[nameStart..<(nameStart + nameLength)], as: UTF8.self)
            offset = nameStart + nameLength + extraLength + commentLength
            let base = (name as NSString).lastPathComponent.lowercased()
            guard wanted.contains(base), uncompressedSize > 0, uncompressedSize <= 65_536 else { continue }
            guard localOffset + 30 <= bytes.count, u32(localOffset) == 0x04034b50 else { throw LabImportError.invalidArchive }
            let localNameLength = u16(localOffset + 26)
            let localExtraLength = u16(localOffset + 28)
            let dataStart = localOffset + 30 + localNameLength + localExtraLength
            guard dataStart + compressedSize <= bytes.count else { throw LabImportError.invalidArchive }
            let compressed = Array(bytes[dataStart..<(dataStart + compressedSize)])
            switch method {
            case 0:
                result[base] = Data(compressed)
            case 8:
                var output = [UInt8](repeating: 0, count: uncompressedSize)
                let written = output.withUnsafeMutableBufferPointer { destination in
                    compressed.withUnsafeBufferPointer { source in
                        compression_decode_buffer(destination.baseAddress!, uncompressedSize,
                                                  source.baseAddress!, compressedSize, nil, COMPRESSION_ZLIB)
                    }
                }
                guard written == uncompressedSize else { throw LabImportError.invalidArchive }
                result[base] = Data(output)
            default:
                throw LabImportError.invalidArchive
            }
        }
        return result
    }
}
