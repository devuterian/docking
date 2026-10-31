import Foundation
import Synchronization

/// ~/Library/Logs/Docking/docking.log 에 한 줄씩 남긴다.
nonisolated enum Log {
    private static let lock = Mutex(())
    private static let url = AppPaths.logs.appending(path: "docking.log")

    static func write(_ message: String) {
        let line = "\(Date.now.ISO8601Format()) \(message)\n"
        lock.withLock { _ in
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }
}
