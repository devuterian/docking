import Foundation

nonisolated enum SessionPhase: Sendable {
    case idle
    case scanning(CardVolume)
    /// 짧게 기다리는 단계. 카드 확인 말고도 NAS 연결, 복사 준비 같은 것.
    case working(String)
    case prompt(CardSummary)
    case nothingNew(CardSummary)
    case uploading(UploadProgress)
    case copying(CopyProgress)
    case finished(SessionReport)
    /// 집에 와서 NAS로 옮길지 묻는다.
    case movePrompt([StagedFolder])
    case moveFinished(MoveReport)
    /// 처리가 끝난 카드를 비울지 묻는다.
    case cleanupPrompt(CardCheck)
    case cleanupFinished(CleanupReport)
    case failed(String)

    /// 애니메이션용. 같은 단계 안에서 값만 바뀔 때는 같은 값이다.
    var step: Int {
        switch self {
        case .idle: 0
        case .scanning: 1
        case .working: 2
        case .prompt: 3
        case .nothingNew: 4
        case .uploading: 5
        case .copying: 6
        case .finished: 7
        case .failed: 8
        case .movePrompt: 9
        case .moveFinished: 10
        case .cleanupPrompt: 11
        case .cleanupFinished: 12
        }
    }
}
