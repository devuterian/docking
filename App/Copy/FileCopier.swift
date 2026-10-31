import Foundation

/// 파일 하나를 임시 이름으로 복사하면서 해시를 재고, 디스크에서 다시 읽어 비교한 다음 정식 이름으로 바꾼다.
/// 원본은 읽기만 하고, 정식 이름 자리에 다른 파일이 있으면 덮어쓰지 않는다.
nonisolated enum FileCopier {
    private static let chunkSize = 4 * 1024 * 1024

    static func copy(_ item: CopyItem, verify: Bool, onBytes: (Int64) -> Void, onVerify: () -> Void) throws -> CopyOutcome {
        let fm = FileManager.default
        try fm.createDirectory(at: item.destination.deletingLastPathComponent(), withIntermediateDirectories: true)

        let target = item.destination
        if fm.fileExists(atPath: target.path) {
            let existingSize = (try? fm.attributesOfItem(atPath: target.path)[.size] as? Int64) ?? -1
            if existingSize == item.file.size, try hash(of: item.file.url, bypassCache: false) == hash(of: target, bypassCache: true) {
                return .alreadyThere
            }
            return .failed(String(localized: "A different file with the same name is already there."))
        }

        let temp = target.deletingLastPathComponent().appending(path: ".\(target.lastPathComponent).docking-part")
        try? fm.removeItem(at: temp)
        guard fm.createFile(atPath: temp.path, contents: nil) else {
            return .failed(String(localized: "Couldn’t create the file. Check that the location is writable."))
        }
        do {
            let sourceHash = try streamCopy(from: item.file.url, to: temp, onBytes: onBytes)
            if verify {
                onVerify()
                // 방금 쓴 데이터가 메모리 캐시에서 나오지 않게, 다시 열고 캐시를 끈 채로 읽는다.
                guard try hash(of: temp, bypassCache: true) == sourceHash else {
                    try? fm.removeItem(at: temp)
                    return .failed(String(localized: "The copy didn’t match the original."))
                }
            }
            // 라이트룸이 날짜를 못 읽는 파일도 있으니 수정 시각을 원본과 맞춘다.
            try? fm.setAttributes([.modificationDate: item.file.modified], ofItemAtPath: temp.path)
            // moveItem은 대상이 있으면 실패한다. 그사이에 다른 파일이 생겼어도 덮어쓰지 않는다.
            try fm.moveItem(at: temp, to: target)
            return .copied
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    private static func streamCopy(from source: URL, to destination: URL, onBytes: (Int64) -> Void) throws -> UInt64 {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        _ = fcntl(output.fileDescriptor, F_NOCACHE, 1)
        var hasher = XXH64()
        while true {
            try Task.checkCancellation()
            // 조각마다 풀을 비운다. 안 그러면 4MB짜리 Data가 작업이 끝날 때까지 쌓인다.
            let count = try autoreleasepool { () throws -> Int in
                guard let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty else { return 0 }
                hasher.update(chunk)
                try output.write(contentsOf: chunk)
                return chunk.count
            }
            if count == 0 { break }
            onBytes(Int64(count))
        }
        try output.synchronize()
        return hasher.finalize()
    }

    static func hash(of url: URL, bypassCache: Bool) throws -> UInt64 {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        if bypassCache { _ = fcntl(input.fileDescriptor, F_NOCACHE, 1) }
        var hasher = XXH64()
        while true {
            try Task.checkCancellation()
            let done = try autoreleasepool { () throws -> Bool in
                guard let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty else { return true }
                hasher.update(chunk)
                return false
            }
            if done { break }
        }
        return hasher.finalize()
    }
}
