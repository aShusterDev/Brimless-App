import Darwin
import Foundation

enum SystemInfo {
    /// Cached once at launch (CPU brand never changes while running).
    static let chipName: String = {
        var size: Int = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Apple Silicon" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 else {
            return "Apple Silicon"
        }
        let raw = buffer.withUnsafeBufferPointer { ptr -> String in
            guard let base = ptr.baseAddress else { return "" }
            return String(cString: base)
        }.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "Apple Silicon" : raw
    }()

    static let isAppleSilicon: Bool = {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }()

    /// Cached once at launch — exact live macOS version (including patch release, e.g. "macOS 27.3.1").
    static let macOSVersionString: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if v.patchVersion > 0 {
            return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        }
        return "macOS \(v.majorVersion).\(v.minorVersion)"
    }()
}

enum ByteFormat {
    /// Zero-allocation file-size formatter (decimal base-1000 matching macOS Finder).
    static func string(_ bytes: UInt64) -> String {
        if bytes == 0 { return "Zero KB" }
        let d = Double(bytes)
        if d >= 1_000_000_000_000 {
            return String(format: "%.2f TB", d / 1_000_000_000_000)
        } else if d >= 1_000_000_000 {
            let gb = d / 1_000_000_000
            return gb >= 100 ? String(format: "%.1f GB", gb) : String(format: "%.2f GB", gb)
        } else if d >= 1_000_000 {
            return String(format: "%.1f MB", d / 1_000_000)
        } else if d >= 1_000 {
            return "\(Int((d / 1_000).rounded())) KB"
        }
        return "\(bytes) bytes"
    }

    /// Zero-allocation memory formatter (binary base-1024 matching macOS Activity Monitor).
    static func memoryString(_ bytes: UInt64) -> String {
        let d = Double(bytes)
        let gb = 1_073_741_824.0
        let mb = 1_048_576.0
        if d >= gb {
            return String(format: "%.2f GB", d / gb)
        }
        return String(format: "%.1f MB", d / mb)
    }

    /// Ultra-compact badge string for collapsed sidebar icons (e.g. "4.3G", "512M", "84K").
    static func compactShort(_ bytes: UInt64) -> String {
        let d = Double(bytes)
        if d >= 1_000_000_000 {
            let gb = d / 1_000_000_000
            return gb >= 10 ? "\(Int(gb.rounded()))G" : String(format: "%.1fG", gb)
        } else if d >= 1_000_000 {
            let mb = d / 1_000_000
            return "\(Int(mb.rounded()))M"
        } else if d >= 1_000 {
            let kb = d / 1_000
            return "\(Int(kb.rounded()))K"
        }
        return "\(bytes)B"
    }
}

enum ShellEscape {
    static func singleQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func appleScriptQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
