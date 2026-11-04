import Foundation
import Observation

/// 앱 설정과 gotohp `upload` 플래그. 바뀔 때마다 UserDefaults에 저장한다.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    @ObservationIgnored private let defaults = UserDefaults.standard

    var insertBehavior: InsertBehavior { didSet { defaults.set(insertBehavior.rawValue, forKey: "insertBehavior") } }
    var account: String { didSet { defaults.set(account, forKey: "account") } }
    var threads: Int { didSet { defaults.set(threads, forKey: "threads") } }
    var saver: Bool { didSet { defaults.set(saver, forKey: "saver") } }
    var useQuota: Bool { didSet { defaults.set(useQuota, forKey: "useQuota") } }
    var albumMode: AlbumMode { didSet { defaults.set(albumMode.rawValue, forKey: "albumMode") } }
    var albumName: String { didSet { defaults.set(albumName, forKey: "albumName") } }
    var force: Bool { didSet { defaults.set(force, forKey: "force") } }
    var deleteAfter: Bool { didSet { defaults.set(deleteAfter, forKey: "deleteAfter") } }
    var disableFilter: Bool { didSet { defaults.set(disableFilter, forKey: "disableFilter") } }
    var dateFromFilename: Bool { didSet { defaults.set(dateFromFilename, forKey: "dateFromFilename") } }
    var exclude: String { didSet { defaults.set(exclude, forKey: "exclude") } }
    var proxy: String { didSet { defaults.set(proxy, forKey: "proxy") } }
    var logLevel: LogLevel { didSet { defaults.set(logLevel.rawValue, forKey: "logLevel") } }
    var pairLivePhotos: Bool { didSet { defaults.set(pairLivePhotos, forKey: "pairLivePhotos") } }
    var uploadIncompleteLivePhotos: Bool { didSet { defaults.set(uploadIncompleteLivePhotos, forKey: "uploadIncompleteLivePhotos") } }
    var updateExistingToLive: Bool { didSet { defaults.set(updateExistingToLive, forKey: "updateExistingToLive") } }
    var ignoreAppleMetadata: Bool { didSet { defaults.set(ignoreAppleMetadata, forKey: "ignoreAppleMetadata") } }

    /// 카드를 넣었을 때 기본으로 Google 포토에 올릴지.
    var uploadEnabled: Bool { didSet { defaults.set(uploadEnabled, forKey: "uploadEnabled") } }
    /// 마지막으로 고른 복사할 곳. nil이면 복사 안 함.
    var lastCopyDestination: CopyDestinationKind? { didSet { defaults.set(lastCopyDestination?.rawValue ?? "none", forKey: "lastCopyDestination") } }
    var verifyCopies: Bool { didSet { defaults.set(verifyCopies, forKey: "verifyCopies") } }
    /// 복사한 사진을 라이트룸 클래식에 등록할지.
    var lightroomEnabled: Bool { didSet { defaults.set(lightroomEnabled, forKey: "lightroomEnabled") } }
    /// 라이트룸에 끝내 못 넣은 작업이 있으면 실행할 셸 명령. 비어 있으면 알리지 않는다.
    var lightroomAlertCommand: String { didSet { defaults.set(lightroomAlertCommand, forKey: "lightroomAlertCommand") } }
    /// 집 Wi-Fi 이름. 근처에 하나라도 보이면 집으로 본다.
    var homeNetworks: [String] { didSet { defaults.set(homeNetworks, forKey: "homeNetworks") } }
    /// Wi-Fi 이름을 못 읽으면 Tailscale로 NAS에 내부 주소로 붙어 있는지 본다.
    var useTailscaleFallback: Bool { didSet { defaults.set(useTailscaleFallback, forKey: "useTailscaleFallback") } }
    /// 밖에서는 Google 포토 업로드를 미루고 집에서 복사본으로 올린다.
    var deferUploadsWhenAway: Bool { didSet { defaults.set(deferUploadsWhenAway, forKey: "deferUploadsWhenAway") } }
    /// Google 포토 업로드 속도를 묶을지. 느린 Wi-Fi에서 다른 일을 할 수 있게 한다.
    var limitUploadSpeed: Bool { didSet { defaults.set(limitUploadSpeed, forKey: "limitUploadSpeed") } }
    /// 묶을 속도(MB/s).
    var uploadSpeedLimitMB: Double { didSet { defaults.set(uploadSpeedLimitMB, forKey: "uploadSpeedLimitMB") } }
    /// 로컬 드라이브에 복사한 폴더를 집에 오면 NAS로 옮긴다.
    var moveToNASAtHome: Bool { didSet { defaults.set(moveToNASAtHome, forKey: "moveToNASAtHome") } }
    /// 로그 폴더 보관 용량(MB). 넘으면 오래된 로그부터 지운다.
    var logRetentionMB: Int { didSet { defaults.set(logRetentionMB, forKey: "logRetentionMB") } }
    var destinations: [CopyDestinationKind: CopyDestination] {
        didSet {
            let encoded = try? JSONEncoder().encode(Dictionary(uniqueKeysWithValues: destinations.map { ($0.key.rawValue, $0.value) }))
            defaults.set(encoded, forKey: "destinations")
        }
    }

    private init() {
        let d = UserDefaults.standard
        insertBehavior = InsertBehavior(rawValue: d.string(forKey: "insertBehavior") ?? "") ?? .ask
        account = d.string(forKey: "account") ?? ""
        threads = d.object(forKey: "threads") as? Int ?? 3
        saver = d.bool(forKey: "saver")
        useQuota = d.bool(forKey: "useQuota")
        albumMode = AlbumMode(rawValue: d.string(forKey: "albumMode") ?? "") ?? .none
        albumName = d.string(forKey: "albumName") ?? ""
        force = d.bool(forKey: "force")
        deleteAfter = d.bool(forKey: "deleteAfter")
        disableFilter = d.bool(forKey: "disableFilter")
        dateFromFilename = d.bool(forKey: "dateFromFilename")
        exclude = d.string(forKey: "exclude") ?? ""
        proxy = d.string(forKey: "proxy") ?? ""
        logLevel = LogLevel(rawValue: d.string(forKey: "logLevel") ?? "") ?? .info
        pairLivePhotos = d.bool(forKey: "pairLivePhotos")
        uploadIncompleteLivePhotos = d.bool(forKey: "uploadIncompleteLivePhotos")
        updateExistingToLive = d.bool(forKey: "updateExistingToLive")
        ignoreAppleMetadata = d.bool(forKey: "ignoreAppleMetadata")
        uploadEnabled = d.object(forKey: "uploadEnabled") as? Bool ?? true
        let last = d.string(forKey: "lastCopyDestination")
        lastCopyDestination = last == "none" ? nil : (CopyDestinationKind(rawValue: last ?? "") ?? .nas)
        verifyCopies = d.object(forKey: "verifyCopies") as? Bool ?? true
        lightroomEnabled = d.object(forKey: "lightroomEnabled") as? Bool ?? true
        lightroomAlertCommand = d.string(forKey: "lightroomAlertCommand") ?? ""
        logRetentionMB = d.object(forKey: "logRetentionMB") as? Int ?? LogStore.defaultRetentionMB
        homeNetworks = d.stringArray(forKey: "homeNetworks") ?? []
        useTailscaleFallback = d.object(forKey: "useTailscaleFallback") as? Bool ?? true
        deferUploadsWhenAway = d.object(forKey: "deferUploadsWhenAway") as? Bool ?? true
        limitUploadSpeed = d.bool(forKey: "limitUploadSpeed")
        uploadSpeedLimitMB = d.object(forKey: "uploadSpeedLimitMB") as? Double ?? 2
        moveToNASAtHome = d.object(forKey: "moveToNASAtHome") as? Bool ?? true
        var saved = CopyDestination.defaults
        if let data = d.data(forKey: "destinations"),
           let decoded = try? JSONDecoder().decode([String: CopyDestination].self, from: data) {
            for (key, value) in decoded {
                if let kind = CopyDestinationKind(rawValue: key) { saved[kind] = value }
            }
        }
        destinations = saved
    }

    /// NAS SMB 주소의 호스트 이름. Tailscale 피어를 찾을 때 쓴다.
    var nasHost: String? {
        destination(.nas).mountURL.flatMap { URL(string: $0)?.host() }
    }

    func destination(_ kind: CopyDestinationKind) -> CopyDestination {
        destinations[kind] ?? CopyDestination.defaults[kind]!
    }

    /// 업로드 속도 제한(바이트/초). 끄면 nil.
    var uploadBytesPerSecond: Double? {
        limitUploadSpeed ? uploadSpeedLimitMB * 1_000_000 : nil
    }

    /// 쉼표로 구분한 폴더 이름 패턴. 앱이 파일을 고를 때 직접 적용한다.
    var excludePatterns: [String] {
        exclude.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    func scanOptions(uploadedKeys: Set<String>, copiedKeys: Set<String>) -> ScanOptions {
        ScanOptions(includeAllFileTypes: disableFilter, ignoreLedger: force, excludePatterns: excludePatterns,
                    uploadedKeys: uploadedKeys, copiedKeys: copiedKeys)
    }

    /// 파일 경로 뒤에 붙일 플래그. 계정은 Session이 확인한 다음 따로 붙인다.
    /// 파일은 앱이 직접 고르므로 `--disable-filter`를 항상 붙인다. 안 그러면 gotohp가 일부 확장자(.hif 등)를 말없이 뺀다.
    /// 진행률을 읽으려고 `--no-tui -l debug`도 항상 붙인다.
    func uploadFlags() -> [String] {
        var args = ["--no-tui", "-l", "debug", "--disable-filter", "--threads", String(threads.clamped(to: 1...16))]
        let trimmedProxy = proxy.trimmingCharacters(in: .whitespaces)
        if !trimmedProxy.isEmpty { args += ["--proxy", trimmedProxy] }
        if saver { args.append("--saver") }
        if useQuota { args.append("--use-quota") }
        if force { args.append("--force") }
        if deleteAfter { args.append("--delete") }
        if dateFromFilename { args.append("--date-from-filename") }
        switch albumMode {
        case .none:
            break
        case .auto:
            args += ["--album", "AUTO"]
        case .custom:
            let name = albumName.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { args += ["--album", name] }
        }
        // 하위 옵션은 짝 맞추기를 켰을 때만 gotohp가 받는다.
        if pairLivePhotos {
            args.append("--pair-live-photos")
            if uploadIncompleteLivePhotos { args.append("--upload-incomplete-live-photos") }
            if updateExistingToLive { args.append("--update-existing-photos-to-live") }
            if ignoreAppleMetadata { args.append("--ignore-apple-metadata") }
        }
        return args
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
