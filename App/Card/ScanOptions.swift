import Foundation

/// 스캔할 때 필요한 설정만 뽑은 값. 백그라운드에서 읽어도 안전하다.
nonisolated struct ScanOptions: Sendable {
    let includeAllFileTypes: Bool
    let ignoreLedger: Bool
    let excludePatterns: [String]
    let uploadedKeys: Set<String>
    /// "nas|이름|크기"처럼 복사할 곳을 앞에 붙인 키.
    let copiedKeys: Set<String>
}
