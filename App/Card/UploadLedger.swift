import Foundation

/// 이미 처리한 카드 파일 목록. 다음에 같은 카드를 꽂았을 때 새 파일만 고르려고 쓴다.
/// 업로드용(uploaded.json)과 복사용(copied.json)을 따로 둔다.
/// 처리할 때마다 메모리에 넣고, 몇 개마다 한 번씩, 그리고 끝날 때 디스크에 쓴다. 쓰기는 백그라운드에서 한다.
final class Ledger {
    private let fileURL: URL
    private(set) var keys: Set<String>
    private var unsaved = 0
    /// 언제 기록했는지. `datesFileName`을 줬을 때만 남긴다. 예전에 기록한 키는 시각이 없다.
    private let datesURL: URL?
    private(set) var dates: [String: Date] = [:]

    /// `migrateLegacyUploadKeys`는 uploaded.json에만 켠다. 예전 업로드 키(이름|크기|수정시각)를 이름|크기로 줄인다.
    init(fileName: String, datesFileName: String? = nil, migrateLegacyUploadKeys: Bool = false) {
        fileURL = AppPaths.support.appending(path: fileName)
        datesURL = datesFileName.map { AppPaths.support.appending(path: $0) }
        if let datesURL, let data = try? Data(contentsOf: datesURL),
           let saved = try? JSONDecoder().decode([String: Date].self, from: data) {
            dates = saved
        }
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([String].self, from: data) else {
            keys = []
            return
        }
        guard migrateLegacyUploadKeys else {
            keys = Set(list)
            return
        }
        keys = Set(list.map { key in
            let parts = key.split(separator: "|")
            return parts.count == 3 && Int(parts[1]) != nil && Int(parts[2]) != nil ? "\(parts[0])|\(parts[1])" : key
        })
    }

    func add(_ key: String) {
        guard keys.insert(key).inserted || datesURL != nil else { return }
        if datesURL != nil { dates[key] = .now }
        unsaved += 1
        if unsaved >= 25 { save() }
    }

    func remove(_ removed: [String]) {
        let before = keys.count
        keys.subtract(removed)
        if datesURL != nil { removed.forEach { dates[$0] = nil } }
        unsaved += before - keys.count
        save()
    }

    func save() {
        guard unsaved > 0 else { return }
        unsaved = 0
        let snapshot = keys
        let url = fileURL
        let datesSnapshot = dates
        let datesURL = datesURL
        Task.detached(priority: .utility) {
            do {
                try JSONEncoder().encode(snapshot.sorted()).write(to: url, options: .atomic)
                if let datesURL { try JSONEncoder().encode(datesSnapshot).write(to: datesURL, options: .atomic) }
            } catch {
                Log.write("ledger save failed \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }
}
