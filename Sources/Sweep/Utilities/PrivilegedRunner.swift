import Foundation

enum PrivilegedError: LocalizedError, Sendable {
    case cancelled
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Authorization was cancelled."
        case .failed(let message):
            return message.isEmpty ? "The privileged operation failed." : message
        }
    }
}

enum PrivilegedRunner {
    static func runShellCommandWithAdminPrivileges(
        _ shellCommand: String,
        prompt: String
    ) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let script = "do shell script \(ShellEscape.appleScriptQuoted(shellCommand)) with prompt \(ShellEscape.appleScriptQuoted(prompt)) with administrator privileges"

                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", script]

                let stderrPipe = Pipe()
                let stdoutPipe = Pipe()
                process.standardError = stderrPipe
                process.standardOutput = stdoutPipe

                do {
                    try process.run()
                    process.waitUntilExit()

                    let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    let errString = String(data: errData, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                    if process.terminationStatus == 0 {
                        continuation.resume()
                    } else if errString.contains("-128") || errString.localizedCaseInsensitiveContains("User canceled") {
                        continuation.resume(throwing: PrivilegedError.cancelled)
                    } else {
                        continuation.resume(throwing: PrivilegedError.failed(errString))
                    }
                } catch {
                    continuation.resume(throwing: PrivilegedError.failed(error.localizedDescription))
                }
            }
        }
    }

    static func movePathsToTrashWithAdminPrivileges(_ urls: [URL], prompt: String) async throws {
        let safeURLs = urls.filter { SystemSafetyGuard.isSafeToTrash($0) }
        guard !safeURLs.isEmpty else { return }
        let trashDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path
        let escapedTrash = ShellEscape.singleQuoted(trashDir)

        var commands: [String] = ["mkdir -p \(escapedTrash)"]
        let timestamp = Int(Date().timeIntervalSince1970)

        for (idx, url) in safeURLs.enumerated() {
            let src = ShellEscape.singleQuoted(url.path)
            let baseName = url.lastPathComponent
            let dest = ShellEscape.singleQuoted("\(trashDir)/\(baseName)")
            let fallbackDest = ShellEscape.singleQuoted("\(trashDir)/\(baseName) (\(timestamp)-\(idx))")
            commands.append(
                "if [ -e \(src) ] || [ -L \(src) ]; then if [ -e \(dest) ]; then /bin/mv -f \(src) \(fallbackDest); else /bin/mv -f \(src) \(dest); fi; fi"
            )
        }

        let combined = commands.joined(separator: " && ")
        try await runShellCommandWithAdminPrivileges(combined, prompt: prompt)
    }
}
