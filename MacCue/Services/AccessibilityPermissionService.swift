import ApplicationServices
import Foundation

final class AccessibilityPermissionService {
    /// Runs an executable with arguments and reports its exit status.
    typealias ProcessRunner = (_ executablePath: String, _ arguments: [String]) throws -> Int32

    private let bundleIdentifier: String?
    private let processRunner: ProcessRunner

    init(
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        processRunner: @escaping ProcessRunner = AccessibilityPermissionService.runProcess
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.processRunner = processRunner
    }

    var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    func requestTrustIfNeeded() -> Bool {
        guard !isTrusted else {
            return true
        }

        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Clears MacCue's Accessibility grant (useful when a rebuilt binary leaves a stale TCC entry).
    /// Runs `tccutil` on a background queue; `completion` is called on the main queue.
    func resetAccessibilityPermission(completion: @escaping (Bool) -> Void = { _ in }) {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
            completion(false)
            return
        }

        let runner = processRunner
        DispatchQueue.global(qos: .utility).async {
            let status = try? runner("/usr/bin/tccutil", ["reset", "Accessibility", bundleIdentifier])
            DispatchQueue.main.async {
                completion(status == 0)
            }
        }
    }

    private static func runProcess(_ executablePath: String, _ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}
