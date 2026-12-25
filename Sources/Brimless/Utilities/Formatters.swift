import Darwin
import Foundation

enum SystemInfo {
    static var chipName: String {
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
    }

    static var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    /// Always reads the exact live macOS version (including patch release, e.g. "macOS 27.3.1").
    static var macOSVersionString: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if v.patchVersion > 0 {
            return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        }
        return "macOS \(v.majorVersion).\(v.minorVersion)"
    }
}

enum ByteFormat {
    static func string(_ bytes: UInt64) -> String {
        let clamped = min(bytes, UInt64(Int64.max))
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: Int64(clamped))
    }

    static func memoryString(_ bytes: UInt64) -> String {
        let clamped = min(bytes, UInt64(Int64.max))
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: Int64(clamped))
    }

    static func gbValue(_ bytes: UInt64) -> Double {
        Double(bytes) / 1_073_741_824.0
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
