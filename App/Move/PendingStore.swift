import Foundation

/// NAS로 옮길 폴더와 나중에 올릴 파일 목록. 앱을 다시 켜도 남는다.
final class PendingStore {
    private let stagedURL = AppPaths.support.appending(path: "staged.json")
    private let deferredURL = AppPaths.support.appending(path: "deferred-uploads.json")
    private(set) var staged: [StagedFolder]
    private(set) var deferred: [DeferredFile]

    init() {
        staged = (try? JSONDecoder().decode([StagedFolder].self, from: Data(contentsOf: stagedURL))) ?? []
        deferred = (try? JSONDecoder().decode([DeferredFile].self, from: Data(contentsOf: deferredURL))) ?? []
    }

    /// 아직 옮길 수 있는(라이트룸에서 직접 옮기라고 표시되지 않은) 폴더.
    var movable: [StagedFolder] { staged.filter { $0.blockedReason == nil } }

    func addStaged(_ folders: [StagedFolder]) {
        for folder in folders where !staged.contains(where: { $0.id == folder.id }) {
            staged.append(folder)
        }
        save()
    }

    func removeStaged(_ folder: StagedFolder) {
        staged.removeAll { $0.id == folder.id }
        save()
    }

    func block(_ folder: StagedFolder, reason: String) {
        guard let index = staged.firstIndex(where: { $0.id == folder.id }) else { return }
        staged[index].blockedReason = reason
        save()
    }

    func addDeferred(_ files: [DeferredFile]) {
        let existing = Set(deferred.map(\.path))
        deferred += files.filter { !existing.contains($0.path) }
        save()
    }

    func removeDeferred(paths: Set<String>) {
        deferred.removeAll { paths.contains($0.path) }
        save()
    }

    /// 폴더를 옮기면 나중에 올릴 파일의 경로도 새 자리로 바꾼다.
    func relocateDeferred(from oldFolder: URL, to newFolder: URL) {
        let prefix = oldFolder.standardizedFileURL.path + "/"
        deferred = deferred.map { file in
            guard file.path.hasPrefix(prefix) else { return file }
            let rest = file.path.dropFirst(prefix.count)
            return DeferredFile(path: newFolder.appending(path: String(rest)).path, size: file.size, modified: file.modified)
        }
        save()
    }

    private func save() {
        do {
            try JSONEncoder().encode(staged).write(to: stagedURL, options: .atomic)
            try JSONEncoder().encode(deferred).write(to: deferredURL, options: .atomic)
        } catch {
            Log.write("pending store save failed: \(error.localizedDescription)")
        }
    }
}
