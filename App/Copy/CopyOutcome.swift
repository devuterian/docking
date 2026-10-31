import Foundation

nonisolated enum CopyOutcome: Sendable {
    /// 새로 복사하고 검증까지 끝났다.
    case copied
    /// 같은 내용의 파일이 이미 그 자리에 있었다.
    case alreadyThere
    case failed(String)
}
