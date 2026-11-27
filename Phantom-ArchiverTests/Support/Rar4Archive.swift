import Foundation

/// RAR 4 archives (the format of RAR 2.9 to 4.x), written by hand, as rar 7 writes only RAR 5: the marker block, the
/// archive header, for each file a header and its data, stored, uncompressed, as made on a Unix host on 1 January 2020,
/// and the end of archive block. Each header starts with the low 16 bits of the CRC32 of the rest of it.
enum Rar4Archive {
    private static let marker = Data([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00])
    private static let unix: UInt8 = 3
    private static let storedMethod: UInt8 = 0x30
    private static let version29: UInt8 = 29
    private static let longBlock: UInt16 = 0x8000
    private static let january2020: UInt32 = (UInt32((2020 - 1980) << 9 | 1 << 5 | 1)) << 16

    static func stored(_ files: [(name: String, data: Data)]) -> Data {
        var archive = marker
        archive += block(type: 0x73, flags: 0, body: le16(0) + le32(0))
        for file in files {
            let name = Data(file.name.utf8), size = UInt32(file.data.count)
            let body = le32(size) + le32(size) + Data([unix]) + le32(HostileArchive.crc32(file.data)) + le32(january2020)
                + Data([version29, storedMethod]) + le16(UInt16(name.count)) + le32(0o100644) + name
            archive += block(type: 0x74, flags: longBlock, body: body) + file.data
        }
        archive += block(type: 0x7B, flags: 0x4000, body: Data())
        return archive
    }

    private static func block(type: UInt8, flags: UInt16, body: Data) -> Data {
        let header = Data([type]) + le16(flags) + le16(UInt16(7 + body.count)) + body
        return le16(UInt16(truncatingIfNeeded: HostileArchive.crc32(header))) + header
    }

    private static func le16(_ value: UInt16) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
    private static func le32(_ value: UInt32) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
}
