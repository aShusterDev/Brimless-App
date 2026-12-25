import Foundation

enum FileSizing {
    static func sizeOfItem(at url: URL) -> UInt64 {
        let fm = FileManager.default
        let resolvedURL = url.resolvingSymlinksInPath()
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let values = try? resolvedURL.resourceValues(forKeys: keys) else {
            return duFallbackBytes(at: resolvedURL)
        }

        if values.isDirectory != true {
            let size = values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0
            return UInt64(max(0, size))
        }

        // Do not skip hidden files inside .app bundles so receipts/internal assets are counted accurately
        let enumOptions: FileManager.DirectoryEnumerationOptions =
            resolvedURL.pathExtension.lowercased() == "app" ? [] : [.skipsHiddenFiles]

        guard let enumerator = fm.enumerator(
            at: resolvedURL,
            includingPropertiesForKeys: Array(keys),
            options: enumOptions,
            errorHandler: { _, _ in true }
        ) else {
            return duFallbackBytes(at: resolvedURL)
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

        if total == 0 {
            return duFallbackBytes(at: resolvedURL)
        }
        return total
    }

    /// Accurate fallback via `/usr/bin/du -sk` for APFS cloned/App Store bundles where resource keys report 0.
    private static func duFallbackBytes(at url: URL) -> UInt64 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/du")
        proc.arguments = ["-sk", url.path]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return 0 }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let str = String(data: data, encoding: .utf8),
               let firstToken = str.split(whereSeparator: { $0 == "\t" || $0 == " " || $0 == "\n" }).first,
               let kilobytes = UInt64(firstToken) {
                return kilobytes * 1024
            }
        } catch {
            return 0
        }
        return 0
    }
}
