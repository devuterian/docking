import DiskArbitration
import Foundation

/// 카드 볼륨의 디스크 정보와 `diskutil` 작업. 이름 붙이기와 포맷에 쓴다.
nonisolated enum CardDisk {
    struct Info: Sendable {
        /// `disk4s1` 같은 이름. 이름을 바꿔도 그대로다.
        let bsdName: String
        let bytes: Int64
    }

    static func info(for volume: URL) -> Info? {
        guard let session = DASessionCreate(kCFAllocatorDefault),
              let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, volume as CFURL),
              let description = DADiskCopyDescription(disk) as? [CFString: Any],
              let bsdName = description[kDADiskDescriptionMediaBSDNameKey] as? String,
              let size = description[kDADiskDescriptionMediaSizeKey] as? NSNumber else { return nil }
        return Info(bsdName: bsdName, bytes: size.int64Value)
    }

    /// 지금 붙어 있는 위치. 이름을 바꾸면 `/Volumes/새 이름`으로 바뀐다.
    static func mountURL(bsdName: String) -> URL? {
        guard let session = DASessionCreate(kCFAllocatorDefault),
              let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, bsdName),
              let description = DADiskCopyDescription(disk) as? [CFString: Any] else { return nil }
        return description[kDADiskDescriptionVolumePathKey] as? URL
    }

    /// 용량으로 정한 카드 이름. 256GB 카드는 `256GB`, 1TB 카드는 `1TB`.
    /// 카드 용량은 표기보다 조금씩 작거나 커서 가장 가까운 2의 거듭제곱으로 맞춘다.
    static func name(forBytes bytes: Int64) -> String {
        let gigabytes = max(Double(bytes) / 1e9, 1)
        let sizes = (0...13).map { 1 << $0 }
        let nominal = sizes.min { abs(log2(Double($0) / gigabytes)) < abs(log2(Double($1) / gigabytes)) } ?? 1
        return nominal >= 1024 ? "\(nominal / 1024)TB" : "\(nominal)GB"
    }

    static func rename(bsdName: String, to name: String) async throws {
        try await diskutil(["rename", bsdName, name])
    }

    /// 볼륨을 exFAT로 지우고 새 이름을 붙인다. 파티션은 그대로 둔다.
    static func format(bsdName: String, name: String) async throws {
        try await diskutil(["eraseVolume", "ExFAT", name, bsdName])
    }

    struct Failure: LocalizedError {
        let output: String
        var errorDescription: String? { output }

        /// 카드를 놓아 주지 않은 앱. `dissented by PID 123 (/Applications/x.app/Contents/MacOS/x)`에서 뽑는다.
        var blockingApp: String? {
            guard let match = output.firstMatch(of: /dissented by PID \d+ \(([^)]+)\)/) else { return nil }
            let path = String(match.1)
            if let app = path.range(of: ".app/") {
                return URL(filePath: String(path[..<app.lowerBound])).lastPathComponent
            }
            return URL(filePath: path).lastPathComponent
        }
    }

    @concurrent
    private static func diskutil(_ arguments: [String]) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/diskutil")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        var data = Data()
        for try await byte in pipe.fileHandleForReading.bytes { data.append(byte) }
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        Log.write("diskutil \(arguments.joined(separator: " ")) → \(process.terminationStatus): \(output)")
        guard process.terminationStatus == 0 else { throw Failure(output: output) }
    }
}
