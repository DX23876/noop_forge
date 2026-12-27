#if os(iOS)
import Foundation
import StrandCore

/// Loads one file of a known size to a place of its own. More bytes than the list promised end it.
enum RegionDownload {
    static func file(_ from: URL, bytes: Int, session: URLSession, onProgress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let aside = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let running = Running()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
                let task = session.downloadTask(with: from) { place, answer, error in
                    running.watch = nil
                    guard let place, (answer as? HTTPURLResponse)?.statusCode == 200 else {
                        continuation.resume(throwing: error ?? URLError(.badServerResponse))
                        return
                    }
                    // The file is gone when this block ends.
                    continuation.resume(with: Result { try FileManager.default.moveItem(at: place, to: aside); return aside })
                }
                running.watch = task.observe(\.countOfBytesReceived) { task, _ in
                    if task.countOfBytesReceived > Int64(bytes) { task.cancel() } else { onProgress(Double(task.countOfBytesReceived) / Double(max(bytes, 1))) }
                }
                running.task = task
                task.resume()
                if Task.isCancelled { task.cancel() }
            }
        } onCancel: { running.task?.cancel() }
    }

    /// What has to live as long as the file is on its way. Set before the task starts, read by its callbacks.
    private final class Running: @unchecked Sendable {
        var task: URLSessionDownloadTask?
        var watch: NSKeyValueObservation?
    }
}
#endif
