import Foundation
import AppKit
import Synchronization

struct ShellResult {
    let status: Int32
    let out: String
    let err: String

    var ok: Bool { status == 0 }
    /// True when the user dismissed an administrator password prompt.
    var wasCanceled: Bool { err.contains("-128") || err.localizedCaseInsensitiveContains("User canceled") }
    var lines: [String] { out.split(separator: "\n").map(String.init) }
}

enum Shell {
    /// Runs a command synchronously. Only use for quick, read-only commands.
    @discardableResult
    static func run(_ path: String, _ args: [String] = []) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
        } catch {
            return ShellResult(status: -1, out: "", err: error.localizedDescription)
        }
        let errData = Mutex(Data())
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            let data = errPipe.fileHandleForReading.readDataToEndOfFile()
            errData.withLock { $0 = data }
            group.leave()
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        return ShellResult(status: process.terminationStatus,
                           out: String(decoding: outData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
                           err: String(decoding: errData.withLock { $0 }, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Runs a command off the main thread.
    static func runAsync(_ path: String, _ args: [String] = []) async -> ShellResult {
        await Task.detached(priority: .userInitiated) { run(path, args) }.value
    }

    /// Runs a shell command line as root, prompting for an administrator password.
    /// Uses in-process NSAppleScript so macOS caches the authorization for ~5 minutes,
    /// which mimics the classic "click the lock" behaviour.
    /// Build `command` with `Shell.quote` for every dynamic argument.
    @MainActor
    static func runAdmin(_ command: String) -> ShellResult {
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let source = "do shell script \"\(escaped)\" with administrator privileges"
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            let number = error[NSAppleScript.errorNumber] as? Int ?? -1
            let message = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
            return ShellResult(status: Int32(truncatingIfNeeded: number), out: "", err: "\(message) (\(number))")
        }
        return ShellResult(status: 0, out: result?.stringValue ?? "", err: "")
    }

    /// Runs an admin command and reports failures (except a canceled password prompt) to the user.
    @MainActor
    @discardableResult
    static func runAdminReporting(_ command: String) -> Bool {
        let result = runAdmin(command)
        if !result.ok && !result.wasCanceled {
            AppModel.shared.showError("The command failed:\n\(command)\n\n\(result.err)")
        }
        return result.ok
    }

    /// Single-quotes an argument for /bin/sh.
    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Runs AppleScript in-process (e.g. System Events). Returns the string result or nil on error.
    @MainActor
    @discardableResult
    static func appleScript(_ source: String) -> String? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            NSLog("AppleScript error: \(error)")
            return nil
        }
        return result?.stringValue ?? ""
    }
}
