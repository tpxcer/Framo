import Foundation
import LocalShotCore
import LocalShotSystemScreenshot

enum SystemScreenshotAdapter {
    private final class ProcessBox: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var cancelled = false

        func attach(_ process: Process) -> Bool {
            lock.lock()
            if cancelled {
                lock.unlock()
                return false
            }
            self.process = process
            lock.unlock()
            return true
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let running = process
            process = nil
            lock.unlock()
            if let running, running.isRunning {
                running.terminate()
            }
        }
    }

    static func capture(
        mode: CaptureMode,
        outputURL: URL,
        format: CaptureOutputFormat = .png,
        showsCursor: Bool = false,
        includesWindowShadow: Bool = true
    ) async throws -> URL? {
        let box = ProcessBox()
        return try await withTaskCancellationHandler {
            try await Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                let process = Process()
                process.executableURL = SystemScreenshotCommand.executableURL
                process.arguments = SystemScreenshotCommand.arguments(
                    for: mode,
                    outputURL: outputURL,
                    format: format,
                    showsCursor: showsCursor,
                    includesWindowShadow: includesWindowShadow
                )

                guard box.attach(process) else {
                    throw CancellationError()
                }
                try process.run()
                process.waitUntilExit()
                try Task.checkCancellation()

                guard process.terminationStatus == 0,
                      FileManager.default.fileExists(atPath: outputURL.path) else {
                    try? FileManager.default.removeItem(at: outputURL)
                    return nil
                }

                return outputURL
            }.value
        } onCancel: {
            box.cancel()
        }
    }

}
