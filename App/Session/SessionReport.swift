import Foundation

/// 카드 하나를 다 처리한 결과. 업로드, 복사, 라이트룸 중 한 것만 들어 있을 수 있다.
nonisolated struct SessionReport: Sendable {
    let upload: UploadProgress?
    let copy: CopyProgress?
    /// 복사를 시작조차 못 했을 때 그 이유. 연결 실패, 공간 부족 등.
    let copyError: String?
    let lightroom: LightroomResult?
    /// 밖이라 집에서 올리기로 미룬 파일 수.
    var deferredUploads = 0
    /// 집에 오면 NAS로 옮길 폴더 수.
    var stagedFolders = 0

    /// 라이트룸이 꺼져 있어서 대기 중인 것은 실패로 보지 않는다. 켜지면 처리된다.
    var isEverythingDone: Bool {
        copyError == nil && (upload?.isEverythingUploaded ?? true) && (copy?.isEverythingCopied ?? true)
            && (lightroom.map { $0.state == .queued || $0.state == .needsUser || $0.isComplete } ?? true)
    }

    var end: UploadEnd? {
        let ends = [upload?.end, copy?.end].compactMap { $0 }
        return ends.first { $0 != .completed } ?? ends.first
    }

    var failures: [FailedFile] {
        (upload?.failures ?? []) + (copy?.failures ?? [])
            + (lightroom?.missing.map { FailedFile(path: $0, error: String(localized: "Not added to Lightroom")) } ?? [])
    }
}
