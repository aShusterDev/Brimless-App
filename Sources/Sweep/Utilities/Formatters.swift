import Foundation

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
