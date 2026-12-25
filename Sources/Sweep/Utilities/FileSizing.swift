import Foundation

enum FileSizing {
    static func sizeOfItem(at url: URL) -> UInt64 {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let values = try? url.resourceValues(forKeys: keys) else {
            return 0
        }

        if values.isSymbolicLink == true {
            return UInt64(values.fileSize ?? 0)
        }

        if values.isDirectory != true {
            let size = values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0
            return UInt64(max(0, size))
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            guard let rv = try? fileURL.resourceValues(forKeys: keys),
                  rv.isRegularFile == true,
                  rv.isSymbolicLink != true else {
                continue
            }
            let size = rv.totalFileAllocatedSize ?? rv.fileAllocatedSize ?? rv.fileSize ?? 0
            total += UInt64(max(0, size))
        }
        return total
    }
}
