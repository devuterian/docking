import Foundation

/// 업로드가 끝나면 gotohp가 stdout으로 내보내는 JSON.
nonisolated struct GotohpSummary: Decodable, Sendable {
    struct Result: Decodable, Sendable {
        let path: String
        let paths: [String]?
        let success: Bool
        let skipped: Bool?
        let skipCode: String?
        let skipReason: String?
        let error: String?

        /// 라이브 포토는 사진과 동영상이 한 결과에 묶여 온다.
        var allPaths: [String] { paths ?? [path] }

        /// 이미 구글 포토에 있어서 건너뛴 경우. 올라간 것과 똑같이 본다.
        var alreadyInLibrary: Bool {
            guard skipped == true else { return false }
            let text = [skipCode, skipReason].compactMap { $0 }.joined(separator: " ").lowercased()
            return text.contains("exist")
        }
    }

    let total: Int
    let succeeded: Int
    let failed: Int
    let skipped: Int
    let results: [Result]?

    static func decode(from data: Data) -> GotohpSummary? {
        guard let start = data.firstIndex(of: UInt8(ascii: "{")) else { return nil }
        return try? JSONDecoder().decode(GotohpSummary.self, from: data[start...])
    }
}
