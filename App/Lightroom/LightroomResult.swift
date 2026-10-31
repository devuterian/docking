import Foundation

/// 플러그인이 남긴 결과 파일을 읽은 것.
nonisolated struct LightroomResult: Sendable {
    enum State: Sendable {
        /// 라이트룸이 꺼져 있거나 플러그인이 아직 안 읽혀서 기다린다.
        case queued
        /// 가져오기 설정이 파일을 옮기거나 복사하게 돼 있어서 가져오기 창을 열어 줬다.
        case needsUser
        /// 플러그인이 끝까지 처리했다.
        case done
        /// 정해진 시간 안에 끝나지 않았다.
        case timedOut
    }

    var state: State
    var expected = 0
    var found = 0
    var added: [String] = []
    var missing: [String] = []
    var foldersDone = 0
    var folderCount = 0
    var errors: [String] = []

    var registered: Int { found + added.count }
    var isComplete: Bool { state == .done && missing.isEmpty && errors.isEmpty && registered >= expected }

    static func parse(_ text: String, folderCount: Int) -> LightroomResult {
        var result = LightroomResult(state: .timedOut, folderCount: folderCount)
        var openedUI = false
        for line in text.split(separator: "\n") {
            if line.hasPrefix("FOLDER ") {
                result.foldersDone += 1
                if let found = Self.number("found=", in: line) { result.found += found }
                if let expected = Self.number("expected=", in: line) { result.expected += expected }
            } else if line.hasPrefix("ADDED ") {
                result.added.append(String(line.dropFirst(6)))
            } else if line.hasPrefix("LATE ") {
                result.found += 1
            } else if line.hasPrefix("MISSING ") {
                result.missing.append(String(line.dropFirst(8)))
            } else if line.hasPrefix("ERROR ") {
                result.errors.append(String(line.dropFirst(6)))
            } else if line.hasPrefix("UI ") {
                openedUI = true
            } else if line == "DONE" {
                result.state = .done
            }
        }
        if openedUI && result.state == .done { result.state = .needsUser }
        return result
    }

    private static func number(_ key: String, in line: Substring) -> Int? {
        guard let range = line.range(of: key) else { return nil }
        return Int(line[range.upperBound...].prefix { $0.isNumber })
    }
}
