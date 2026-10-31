import AppKit
import Observation

/// 카드 하나를 처리하는 흐름. Google 포토에 먼저 올리고, 그다음 고른 곳에 복사한다.
/// 패널과 메뉴바가 같이 본다.
@Observable
final class Session {
    private(set) var phase: SessionPhase = .idle
    private(set) var presentCard: CardVolume?
    /// gotohp에 저장된 계정. 막힌 계정은 뺀다.
    private(set) var accounts: [GotohpAccount] = []
    /// gotohp 활성 계정. 막힌 계정이어도 그대로 둔다. 그래야 그 계정으로 올리는 걸 막을 수 있다.
    private(set) var activeAccount: GotohpAccount?
    /// 묻기 화면에 보여 줄 복사할 곳 상태.
    private(set) var copyTargets: [CopyTarget] = []
    /// 마지막으로 끝난 작업의 세션 로그. "로그 복사"가 이걸 쓴다.
    private(set) var lastLogURL: URL?
    private(set) var gotohpVersion: String?
    /// 라이트룸 클래식이 켜져 있는지. 켜고 끌 때마다 바뀐다.
    private(set) var lightroomRunning = LightroomBridge.isRunning
    /// 집인지 밖인지.
    private(set) var homeStatus: HomeStatus = .unknown(reason: "")
    /// 밖일 때 이번 카드를 어떻게 올릴지. 묻기 화면에서 고른다. 밖에서는 사진만 먼저 올리는 걸 기본으로 한다.
    var awayUploadMode: AwayUploadMode = .photosOnly
    /// NAS로 옮길 폴더 수와 나중에 올릴 파일 수. 메뉴바와 설정에서 보여 준다.
    private(set) var stagedCount = 0
    private(set) var deferredCount = 0
    var panelVisible = false {
        didSet { onPanelVisibilityChange?(panelVisible) }
    }

    @ObservationIgnored var onPanelVisibilityChange: ((Bool) -> Void)?
    @ObservationIgnored let settings = AppSettings.shared
    @ObservationIgnored private let uploadLedger = Ledger(fileName: "uploaded.json", migrateLegacyUploadKeys: true)
    @ObservationIgnored private let copyLedger = Ledger(fileName: "copied.json", datesFileName: "copied-dates.json")
    @ObservationIgnored private let speeds = SpeedHistory()
    @ObservationIgnored private var upload: GotohpUpload?
    /// 업로드 속도를 묶는 로컬 프록시. 한 번 띄우면 앱이 꺼질 때까지 둔다.
    @ObservationIgnored private var throttle: UploadThrottle?
    @ObservationIgnored private var throttlePort: UInt16?
    @ObservationIgnored private var copyJob: CopyJob?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var log: SessionLog?
    @ObservationIgnored let pending = PendingStore()
    @ObservationIgnored private var homeDetector: HomeDetector?
    /// 밖이라 복사 위치를 NAS에서 로컬 드라이브로 바꿨으면, 집에 오면 되돌린다. 앱을 다시 켜도 기억한다.
    @ObservationIgnored private var switchedAwayFromNAS: Bool {
        get { UserDefaults.standard.bool(forKey: "switchedAwayFromNAS") }
        set { UserDefaults.standard.set(newValue, forKey: "switchedAwayFromNAS") }
    }
    /// 라이트룸 단계에서는 카드를 빼도 멈추지 않는다. 파일은 이미 복사됐다.
    @ObservationIgnored private var inLightroomStep = false
    /// 사용자가 멈추거나 카드가 빠지면 남은 일을 시작하지 않는다.
    @ObservationIgnored private var pendingEnd: UploadEnd?

    /// 한 번에 gotohp에 넘기는 파일 수. 인자가 너무 길면 프로세스가 시작조차 못 한다.
    private static let batchSize = 500

    var isBusy: Bool {
        switch phase {
        case .scanning, .working, .uploading, .copying: true
        default: false
        }
    }

    /// 설정에서 고른 계정, 없으면 gotohp 활성 계정.
    var uploadAccount: String? {
        settings.account.isEmpty ? activeAccount?.email : settings.account
    }

    func refreshAccounts() async {
        guard let executable = Gotohp.executableURL else { return }
        if gotohpVersion == nil { gotohpVersion = await Gotohp.version(executable: executable) }
        let list = await Gotohp.accounts(executable: executable)
        accounts = list.filter { !$0.isBlocked }
        activeAccount = list.first(where: \.isActive)
    }

    // MARK: 카드 이벤트

    func cardInserted(_ card: CardVolume) {
        Log.write("card inserted \(card.url.path)")
        presentCard = card
        cleanedCardURL = nil
        guard !isBusy else { return }
        // 카드마다 용량으로 이름을 붙인다(256GB). 카메라에서 포맷해서 이름이 바뀌어도 다시 붙인다.
        // USB로 붙인 카메라(DJI 등)는 카메라가 붙인 이름을 그대로 둔다.
        if CardWatcher.isSDSlot(card.url), let disk = CardDisk.info(for: card.url),
           card.name != CardDisk.name(forBytes: disk.bytes) {
            let name = CardDisk.name(forBytes: disk.bytes)
            phase = .scanning(card)
            panelVisible = true
            work = Task {
                do {
                    try await CardDisk.rename(bsdName: disk.bsdName, to: name)
                } catch {
                    Log.write("card rename failed: \(error.localizedDescription)")
                }
                guard !Task.isCancelled else { return }
                let renamed = CardDisk.mountURL(bsdName: disk.bsdName).flatMap(CardWatcher.inspect) ?? card
                presentCard = renamed
                scan(renamed, startRightAway: settings.insertBehavior == .start)
            }
            return
        }
        scan(card, startRightAway: settings.insertBehavior == .start)
    }

    /// 이름이 바뀌면 다시 마운트되지 않고 경로만 바뀐다.
    func cardRenamed(from oldURL: URL, to card: CardVolume?) {
        guard presentCard?.url.standardizedFileURL == oldURL.standardizedFileURL else { return }
        Log.write("card renamed \(oldURL.path) → \(card?.url.path ?? "not a card")")
        presentCard = card
    }

    func cardPresentAtLaunch(_ card: CardVolume) {
        presentCard = card
    }

    func cardRemoved(at url: URL) {
        guard presentCard?.url.standardizedFileURL == url.standardizedFileURL else { return }
        presentCard = nil
        // 미룬 업로드나 NAS로 옮기기는 카드와 상관없다.
        guard cardActivity else { return }
        switch phase {
        case .working where inLightroomStep || formatting:
            // 포맷하면 카드가 잠깐 빠졌다가 새 이름으로 다시 붙는다.
            break
        case .working where checkingCleanup, .cleanupPrompt:
            work?.cancel()
            checkingCleanup = false
            phase = .idle
            panelVisible = false
        case .uploading, .copying, .working:
            stop(as: .cardRemoved)
        case .prompt, .nothingNew, .scanning:
            work?.cancel()
            phase = .idle
            panelVisible = false
        default:
            break
        }
    }

    /// 메뉴바의 "이 카드 업로드", 또는 앱을 다시 열었을 때.
    func checkPresentCard() {
        guard let card = presentCard, !isBusy else {
            panelVisible = true
            return
        }
        scan(card, startRightAway: false)
    }

    func reopen() {
        switch phase {
        case .idle, .finished, .failed, .nothingNew:
            checkPresentCard()
        default:
            panelVisible = true
        }
    }

    private func scan(_ card: CardVolume, startRightAway: Bool) {
        phase = .scanning(card)
        panelVisible = true
        let options = settings.scanOptions(uploadedKeys: uploadLedger.keys, copiedKeys: copyLedger.keys)
        work = Task {
            // 카드를 넣을 때마다 집인지 다시 본다. 받아 둔 Wi-Fi 목록을 쓰니 빠르다.
            if let detector = homeDetector { homeStatus = await detector.check() }
            // 카드를 넣었을 때 집이면 밖에서 바꿔 둔 복사 위치를 바로 되돌린다.
            if homeStatus.isHome && switchedAwayFromNAS {
                settings.lastCopyDestination = .nas
                switchedAwayFromNAS = false
            }
            var summary = await CardScanner.scan(card, options: options)
            guard !Task.isCancelled else { return }
            if let limit = Self.testLimit { summary = summary.limited(to: limit) }
            Log.write("scan done all=\(summary.allFiles.count) upload=\(summary.newFiles.count)")
            if homeStatus.isAway, settings.lastCopyDestination == .nas, settings.destination(.drive2).mountedVolume != nil {
                // 밖에서는 NAS가 인터넷 너머라 느리다. 로컬 드라이브에 받아 두고 집에서 옮긴다.
                settings.lastCopyDestination = .drive2
                switchedAwayFromNAS = true
            }
            awayUploadMode = .photosOnly
            refreshCopyTargets(for: summary)
            let copyCount = settings.lastCopyDestination.map { filesToCopy(summary, to: $0).count } ?? 0
            let uploadCount = settings.uploadEnabled ? summary.newFiles.count : 0
            if uploadCount == 0 && copyCount == 0 {
                phase = .nothingNew(summary)
            } else if startRightAway {
                await run(summary)
            } else {
                phase = .prompt(summary)
            }
        }
    }

    /// 그곳에 복사할 파일. 나중에 NAS로 옮길 로컬 드라이브라면 NAS에 이미 있는 파일은 다시 받지 않는다.
    /// 로컬 사본은 NAS로 옮기려고 잠깐 두는 것이라, NAS에 있는 파일을 또 받으면 같은 사진이 두 군데 생긴다.
    func filesToCopy(_ summary: CardSummary, to kind: CopyDestinationKind) -> [MediaFile] {
        let files = summary.filesToCopy(to: settings.destination(kind))
        guard kind != .nas, settings.moveToNASAtHome, homeStatus.isAway || switchedAwayFromNAS else { return files }
        let notOnNAS = Set(summary.filesToCopy(to: settings.destination(.nas)).map(\.url.path))
        return files.filter { notOnNAS.contains($0.url.path) }
    }

    /// 복사할 곳마다 붙어 있는지, 남은 공간, 예상 시간을 다시 잰다.
    func refreshCopyTargets(for summary: CardSummary) {
        copyTargets = CopyDestinationKind.allCases.map { kind in
            let bytes = filesToCopy(summary, to: kind).reduce(0) { $0 + $1.size }
            return CopyTarget.resolve(kind, settings.destination(kind), bytes: bytes, speeds: speeds)
        }
    }

    /// 테스트용: `--limit=N`이면 앞에서 N개만 다룬다.
    private static let testLimit: Int? = ProcessInfo.processInfo.arguments
        .first { $0.hasPrefix("--limit=") }
        .flatMap { Int($0.dropFirst("--limit=".count)) }

    /// 테스트용: `--stop-after=N`이면 업로드 N개가 끝났을 때 중지를 누른 것처럼 한다.
    private static let testStopAfter: Int? = ProcessInfo.processInfo.arguments
        .first { $0.hasPrefix("--stop-after=") }
        .flatMap { Int($0.dropFirst("--stop-after=".count)) }

    // MARK: 전체 흐름

    /// 묻기 화면의 "시작". 이미 진행 중이면 아무것도 안 한다.
    func confirm(_ summary: CardSummary) {
        guard case .prompt = phase else { return }
        phase = .working(String(localized: "Getting ready…"))
        work = Task { await run(summary) }
    }

    private func run(_ summary: CardSummary) async {
        pendingEnd = nil
        lastSummary = summary
        if gotohpVersion == nil, let executable = Gotohp.executableURL {
            gotohpVersion = await Gotohp.version(executable: executable)
        }
        startLog(for: summary)
        var uploadResult: UploadProgress?
        var copyResult: CopyProgress?
        var copyError: String?
        var lightroomResult: LightroomResult?

        // 밖이면 지금 안 올리는 파일 중 이번에 복사할 것만 집에서 복사본으로 올린다.
        // "전부 집에서"일 때 복사 안 되는 파일(이미 복사돼 있다고 기록된 것 등)은 카드가 꽂혀 있을 때 올린다.
        // "사진만"일 때 나머지 중 복사 안 되는 파일은 이번에 안 올린다. 카드에 남아 있으니 다음에 꽂으면 다시 고른다.
        let mode = effectiveAwayUploadMode
        let copyCandidates = Set(settings.lastCopyDestination.map { filesToCopy(summary, to: $0).map(\.url.path) } ?? [])
        let later = summary.newFiles.filter { !mode.uploadsNow($0) }
        let deferredPaths = Set(later.map(\.url.path)).intersection(copyCandidates)
        if mode != .all {
            log?.write("INFO", "away (\(homeStatus.reason)) mode=\(mode); \(deferredPaths.count) uploads deferred until home, \(later.count - deferredPaths.count) skipped")
        }
        let uploadNow = summary.withNewFiles(summary.newFiles.filter {
            mode == .photosOnly ? mode.uploadsNow($0) : !deferredPaths.contains($0.url.path)
        })
        if settings.uploadEnabled && !uploadNow.newFiles.isEmpty {
            switch await runUpload(uploadNow) {
            case .success(let progress): uploadResult = progress
            case .failure(let message):
                fail(message)
                return
            }
        }

        if pendingEnd == nil, let kind = settings.lastCopyDestination {
            let files = filesToCopy(summary, to: kind)
            if !files.isEmpty {
                switch await runCopy(files, to: kind) {
                case .success(let progress): copyResult = progress
                case .failure(let message):
                    Log.write("copy failed: \(message)")
                    if uploadResult == nil && pendingEnd == nil {
                        fail(message)
                        return
                    }
                    // 업로드는 됐는데 복사를 못 했으면 결과 화면에 그대로 보여 준다. "모두 완료"가 뜨면 안 된다.
                    if pendingEnd == nil { copyError = message }
                }
            }
        }

        var report = SessionReport(upload: nil, copy: nil, copyError: nil, lightroom: nil)
        // 지금 올리려다 못 올린 파일(인터넷이 끊기는 등)도 복사됐으면 집에서 복사본으로 마저 올린다.
        // 집에서 파일 하나가 실패한 건 다시 올려도 또 실패하니, 업로드가 중간에 끊겼거나 밖이라 인터넷 탓일 때만 본다.
        let uploadCutShort = homeStatus.isAway || (uploadResult.map { $0.end != .completed } ?? false)
        let unfinished = settings.uploadEnabled && uploadCutShort
            ? uploadNow.newFiles.filter { !uploadLedger.keys.contains($0.ledgerKey) && copyResult?.destinationsBySource[$0.url.path] != nil }
            : []
        if !unfinished.isEmpty { log?.write("INFO", "\(unfinished.count) uploads didn’t finish; finishing them at home from the copy") }
        if (!deferredPaths.isEmpty || !unfinished.isEmpty) && settings.uploadEnabled {
            let deferredFiles = summary.newFiles.filter { deferredPaths.contains($0.url.path) } + unfinished
            let deferred = deferredFiles.compactMap { file -> DeferredFile? in
                guard let destination = copyResult?.destinationsBySource[file.url.path] else { return nil }
                return DeferredFile(path: destination.path, size: file.size, modified: file.modified)
            }
            pending.addDeferred(deferred)
            report.deferredUploads = deferred.count
            log?.write("INFO", "deferred uploads +\(deferred.count)")
            // 복사에 실패한 파일은 미룰 수 없다. 카드가 꽂혀 있으니 지금 올린다.
            let copiedSources = Set(copyResult?.destinationsBySource.keys.map { $0 } ?? [])
            let notCopied = deferredFiles.filter { !copiedSources.contains($0.url.path) }
            if !notCopied.isEmpty && pendingEnd == nil && presentCard != nil && mode != .photosOnly {
                log?.write("WARN", "\(notCopied.count) deferred files weren’t copied; uploading them now")
                if case .success(let progress) = await runUpload(summary.withNewFiles(notCopied)) { uploadResult = progress }
            }
        }
        if let copyResult {
            // 밖이라서 로컬 드라이브에 받은 경우만 집에서 NAS로 옮긴다. 집에서 일부러 보관용 드라이브에 복사한 건 그대로 둔다.
            if copyResult.kind != .nas && settings.moveToNASAtHome && (homeStatus.isAway || switchedAwayFromNAS) {
                let staged = stagedFolders(for: copyResult)
                pending.addStaged(staged)
                report.stagedFolders = staged.count
                log?.write("INFO", "staged for NAS: \(staged.map(\.relative).joined(separator: ", "))")
            }
            refreshPendingCounts()
        }

        // NAS에 복사했으면, 같은 사진을 로컬 드라이브에 받아 둔 게 라이트룸에 따로 들어가지 않게 먼저 정리한다.
        if copyResult?.kind == .nas { redirectStagedToNAS() }

        if pendingEnd == nil, settings.lightroomEnabled, LightroomBridge.isInstalled,
           let copyResult, !copyResult.savedDestinations.isEmpty {
            lightroomResult = await runLightroom(copyResult.savedDestinations, root: copyResult.root)
        }

        uploadLedger.save()
        copyLedger.save()
        if uploadResult == nil && copyResult == nil && copyError == nil {
            finishLog("END nothing to do")
            phase = .idle
            panelVisible = false
            return
        }
        report = SessionReport(upload: uploadResult, copy: copyResult, copyError: copyError, lightroom: lightroomResult,
                               deferredUploads: report.deferredUploads, stagedFolders: report.stagedFolders)
        if let copyError { log?.write("ERROR", "copy: \(copyError)") }
        finishLog("END \(report.isEverythingDone ? "all done" : "needs attention") end=\(report.end.map { "\($0)" } ?? "none") failures=\(report.failures.count)")
        phase = .finished(report)
        panelVisible = true
    }

    private func fail(_ message: String) {
        uploadLedger.save()
        copyLedger.save()
        log?.write("ERROR", message)
        finishLog("END failed")
        phase = .failed(message)
        panelVisible = true
    }

    // MARK: 로그

    private func startLog(for summary: CardSummary) {
        let log = SessionLog(cardName: summary.card.name)
        self.log = log
        log.write("INFO", "app=Docking \(LogStore.appVersion) macOS=\(LogStore.systemVersion) gotohp=\(gotohpVersion ?? "unknown") timeZone=\(TimeZone.current.identifier) started=\(Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current)))")
        log.write("INFO", "card=\(summary.card.url.path) files=\(summary.allFiles.count) bytes=\(summary.allFiles.reduce(0) { $0 + $1.size }) newForUpload=\(summary.newFiles.count)")
        let destination = settings.lastCopyDestination.map { settings.destination($0) }
        log.write("INFO", "upload=\(settings.uploadEnabled) copyTo=\(destination.map { $0.root().path } ?? "none") verify=\(settings.verifyCopies)")
        log.write("INFO", "gotohpFlags=\(settings.uploadFlags().joined(separator: " "))")
    }

    private func finishLog(_ line: String) {
        guard let log else { return }
        log.write("INFO", line)
        log.close()
        lastLogURL = log.url
        self.log = nil
        let maxMB = settings.logRetentionMB
        Task { await LogStore.prune(maxMB: maxMB) }
    }

    /// 파일마다 결과를 한 줄씩 남긴다. 성공도 남겨서 무엇이 됐는지 나중에 확인할 수 있게 한다.
    private func logUploadResults(_ progress: UploadProgress) {
        guard let log else { return }
        let failures = Dictionary(progress.failures.map { ($0.path, $0.error) }) { first, _ in first }
        for file in progress.summary.newFiles {
            let path = file.url.path
            if let error = failures[path] {
                log.write("FAIL", "upload \(path) — \(error)")
            } else {
                log.write("OK", "upload \(path) size=\(file.size)")
            }
        }
        log.write("INFO", "upload end=\(progress.end.map { "\($0)" } ?? "none") uploaded=\(progress.uploadedFiles)/\(progress.totalFiles) bytes=\(progress.uploadedBytes) seconds=\(Int(progress.elapsed)) avgBps=\(Int(progress.averageBytesPerSecond ?? 0))")
    }

    private func logCopyResults(_ progress: CopyProgress) {
        guard let log else { return }
        let failures = Dictionary(progress.failures.map { ($0.path, $0.error) }) { first, _ in first }
        for file in progress.files {
            let path = file.url.path
            if let error = failures[path] {
                log.write("FAIL", "copy \(path) — \(error)")
            } else {
                log.write("OK", "copy \(path) size=\(file.size)")
            }
        }
        log.write("INFO", "copy end=\(progress.end.map { "\($0)" } ?? "none") saved=\(progress.savedFiles)/\(progress.totalFiles) transferred=\(progress.transferredBytes) seconds=\(Int(progress.elapsed)) avgBps=\(Int(progress.averageBytesPerSecond ?? 0)) root=\(progress.root.path)")
    }

    func copyLastLog() {
        guard let lastLogURL else { return }
        LogStore.copyToClipboard(lastLogURL, gotohpVersion: gotohpVersion)
    }

    // MARK: 업로드

    private enum StepResult<Value> {
        case success(Value)
        case failure(String)
    }

    private func runUpload(_ summary: CardSummary) async -> StepResult<UploadProgress> {
        guard let executable = Gotohp.executableURL else {
            return .failure(String(localized: "gotohp isn’t installed. Put gotohp.app in Applications, then try again."))
        }
        // 업로드 직전에 계정을 다시 확인한다. 활성 계정이 바뀌었을 수도 있다.
        await refreshAccounts()
        guard let account = uploadAccount else {
            return .failure(String(localized: "No Google account is signed in to gotohp. Sign in with gotohp, then try again."))
        }
        guard !Gotohp.blockedAccountDomains.contains(where: { account.lowercased().hasSuffix($0) }) else {
            return .failure(String(localized: "gotohp is set to \(account), which Docking won’t upload to. Pick your own account in Settings."))
        }

        phase = .uploading(UploadProgress(summary: summary, account: account))
        panelVisible = true
        log?.write("INFO", "upload start account=\(account) files=\(summary.newFiles.count) bytes=\(summary.newBytes)")

        var flags = settings.uploadFlags() + ["--account", account]
        // 직접 넣은 프록시가 없으면 속도 제한 프록시를 거친다. 업로드 중에 제한을 켜고 끌 수 있게 끌 때도 거친다.
        if settings.proxy.trimmingCharacters(in: .whitespaces).isEmpty, let port = await throttleProxyPort() {
            flags += ["--proxy", "http://127.0.0.1:\(port)"]
            log?.write("INFO", "speed limit=\(settings.uploadBytesPerSecond.map { "\(Int($0)) B/s" } ?? "off") proxyPort=\(port)")
        }
        let logLevel = settings.logLevel
        let filesByPath = Dictionary(summary.newFiles.map { ($0.url.path, $0) }) { first, _ in first }
        let batches = stride(from: 0, to: summary.newFiles.count, by: Self.batchSize).map {
            Array(summary.newFiles[$0..<min($0 + Self.batchSize, summary.newFiles.count)])
        }

        var end = UploadEnd.completed
        for batch in batches {
            if let pendingEnd {
                end = pendingEnd
                break
            }
            let job = GotohpUpload(executable: executable, files: batch.map(\.url), flags: flags, logLevel: logLevel)
            do {
                try job.start()
            } catch {
                Log.write("gotohp start failed: \(error.localizedDescription)")
                log?.write("ERROR", "gotohp start failed: \(error.localizedDescription)")
                end = .crashed
                break
            }
            upload = job
            var gotSummary = false
            var exitCode: Int32 = 0
            for await event in job.events {
                switch event {
                case let .fileDone(path, success, error):
                    recordUpload(path: path, error: success ? nil : (error ?? ""), filesByPath: filesByPath)
                case let .finished(code, result):
                    exitCode = code
                    if let result {
                        gotSummary = true
                        apply(result, filesByPath: filesByPath)
                    }
                }
            }
            upload = nil
            log?.write(exitCode == 0 && gotSummary ? "INFO" : "WARN", "gotohp batch files=\(batch.count) exit=\(exitCode) summary=\(gotSummary) rawLog=\(job.logURL.path)")
            if let pendingEnd {
                end = pendingEnd
                break
            }
            if !gotSummary || exitCode != 0 {
                Log.write("gotohp batch ended code=\(exitCode) summary=\(gotSummary)")
                end = .crashed
                break
            }
        }

        uploadLedger.save()
        guard case .uploading(var progress) = phase else {
            return .failure(String(localized: "gotohp stopped before uploading anything. Open the log to see why."))
        }
        progress.end = end
        progress.finished = .now
        progress.stopping = false
        logUploadResults(progress)
        if end == .crashed && progress.doneFiles == 0 {
            return .failure(String(localized: "gotohp stopped before uploading anything. Open the log to see why."))
        }
        return .success(progress)
    }

    /// 속도 제한 프록시를 띄우고 포트를 돌려준다. 못 띄우면 nil이고 제한 없이 올린다.
    private func throttleProxyPort() async -> UInt16? {
        if let throttlePort { return throttlePort }
        do {
            let throttle = try UploadThrottle()
            throttle.bytesPerSecond = settings.uploadBytesPerSecond
            let port = try await throttle.start()
            self.throttle = throttle
            throttlePort = port
            return port
        } catch {
            Log.write("upload throttle start failed: \(error.localizedDescription)")
            log?.write("WARN", "upload throttle start failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// 속도 제한을 켜고 끄거나 속도를 바꿨을 때. 올리는 중이면 바로 적용된다.
    func applyUploadSpeedLimit() {
        throttle?.bytesPerSecond = settings.uploadBytesPerSecond
        log?.write("INFO", "speed limit changed to \(settings.uploadBytesPerSecond.map { "\(Int($0)) B/s" } ?? "off")")
    }

    func setUploadSpeedLimited(_ limited: Bool) {
        settings.limitUploadSpeed = limited
        applyUploadSpeedLimit()
    }

    private func recordUpload(path: String, error: String?, filesByPath: [String: MediaFile]) {
        // 넘기지 않은 파일(경로 표기가 다른 경우 등)은 세지 않는다.
        guard case .uploading(var progress) = phase, let file = filesByPath[path] else { return }
        if progress.record(path: path, size: file.size, error: error) {
            uploadLedger.add(file.ledgerKey)
        }
        phase = .uploading(progress)
        if let stopAfter = Self.testStopAfter, progress.doneFiles == stopAfter { cancelUpload() }
    }

    /// 묶음 하나가 끝나면 JSON 결과로 맞춘다. 로그를 놓친 파일, Live Photo의 동영상, 이미 있던 파일까지 여기서 잡힌다.
    private func apply(_ summary: GotohpSummary, filesByPath: [String: MediaFile]) {
        for result in summary.results ?? [] {
            let error: String? = if result.success || result.alreadyInLibrary {
                nil
            } else {
                result.error ?? result.skipReason ?? String(localized: "Skipped by gotohp.")
            }
            for path in result.allPaths {
                recordUpload(path: path, error: error, filesByPath: filesByPath)
            }
        }
    }

    // MARK: 복사

    private func runCopy(_ files: [MediaFile], to kind: CopyDestinationKind) async -> StepResult<CopyProgress> {
        let destination = settings.destination(kind)
        var volume = destination.mountedVolume
        if volume == nil, let mountURL = destination.mountURL {
            phase = .working(String(localized: "Connecting to \(destination.volumeName)…"))
            log?.write("INFO", "mounting \(mountURL)")
            volume = await NASMounter.mount(mountURL)
            log?.write(volume == nil ? "WARN" : "INFO", "mount result=\(volume?.path ?? "failed")")
        }
        guard pendingEnd == nil, !Task.isCancelled else { return .failure(String(localized: "Stopped")) }
        guard let volume else {
            return .failure(String(localized: "Couldn’t connect to \(destination.volumeName). Check that it’s turned on and connected, then try again."))
        }
        let root = destination.root(onVolume: volume)
        let bytes = files.reduce(0) { $0 + $1.size }
        let free = CopyDestination.freeBytes(on: volume)
        if let free, free < bytes {
            return .failure(String(localized: "\(destination.volumeName) doesn’t have enough space. \(Format.bytes(bytes)) is needed, but only \(Format.bytes(free)) is free."))
        }
        phase = .working(String(localized: "Preparing to copy…"))
        let items = await CopyPlanner.plan(files, root: root)
        // 날짜를 읽는 동안 중지했거나 카드를 뺐으면 복사를 시작하지 않는다.
        guard pendingEnd == nil, !Task.isCancelled else { return .failure(String(localized: "Stopped")) }
        let filesByPath = Dictionary(files.map { ($0.url.path, $0) }) { first, _ in first }
        phase = .copying(CopyProgress(kind: kind, destinationName: destination.volumeName, root: root, files: files))
        log?.write("INFO", "copy start root=\(root.path) files=\(files.count) bytes=\(bytes) free=\(free.map(String.init) ?? "unknown")")

        var cancelled = await follow(CopyJob(items: items, verify: settings.verifyCopies), to: destination, filesByPath: filesByPath)
        // NAS 연결이 중간에 다시 붙으면서, 복사·검증까지 끝난 파일이 NAS에서 사라진 적이 있다(Shares.app NFS).
        // 끝나면 그 자리에 정말 있는지 크기로 다시 보고, 없으면 한 번 더 복사한다. 그래도 없으면 실패로 남긴다.
        if !cancelled, pendingEnd == nil, case .copying(var progress) = phase {
            let vanished = items.filter { progress.destinationsBySource[$0.file.url.path] == $0.destination && !Self.isThere($0) }
            if !vanished.isEmpty {
                log?.write("WARN", "\(vanished.count) copied files aren’t at the destination; copying again: \(vanished.map(\.destination.lastPathComponent).joined(separator: ", "))")
                for item in vanished { progress.forget(item.file) }
                copyLedger.remove(vanished.map { CardSummary.copyKey(destination, $0.file) })
                phase = .copying(progress)
                cancelled = await follow(CopyJob(items: vanished, verify: settings.verifyCopies), to: destination, filesByPath: filesByPath)
                if case .copying(var again) = phase {
                    for item in vanished where again.destinationsBySource[item.file.url.path] != nil && !Self.isThere(item) {
                        again.forget(item.file)
                        again.record(item.file, destination: item.destination,
                                     outcome: .failed(String(localized: "The copy disappeared from the destination. Check the connection, then try again.")))
                        copyLedger.remove([CardSummary.copyKey(destination, item.file)])
                    }
                    phase = .copying(again)
                }
            }
        }
        copyLedger.save()

        guard case .copying(var progress) = phase else { return .failure(String(localized: "Copy failed")) }
        // NAS가 막혀 결과를 기다리지 않고 끝낸 경우에도 중지 이유를 남긴다.
        progress.end = pendingEnd ?? (cancelled ? .stopped : .completed)
        progress.finished = .now
        progress.stopping = false
        logCopyResults(progress)
        if !cancelled, let speed = progress.averageBytesPerSecond, progress.transferredBytes > 50_000_000 {
            speeds.record(speed, for: kind)
        }
        return .success(progress)
    }

    /// 복사 작업의 진행을 화면과 복사 기록에 반영한다. 중지됐으면 true.
    private func follow(_ job: CopyJob, to destination: CopyDestination, filesByPath: [String: MediaFile]) async -> Bool {
        copyJob = job
        defer { copyJob = nil }
        var cancelled = false
        for await event in job.events {
            guard case .copying(var progress) = phase else { continue }
            switch event {
            case .bytes(let count):
                progress.addBytes(count)
            case .verifying(let path):
                progress.verifyingName = URL(filePath: path).lastPathComponent
            case let .fileDone(path, destinationURL, outcome):
                guard let file = filesByPath[path] else { continue }
                progress.record(file, destination: destinationURL, outcome: outcome)
                if case .failed = outcome {} else {
                    copyLedger.add(CardSummary.copyKey(destination, file))
                }
            case .finished(let wasCancelled):
                cancelled = wasCancelled
            }
            phase = .copying(progress)
        }
        return cancelled
    }

    /// 복사한 자리에 같은 크기의 파일이 있는지.
    nonisolated private static func isThere(_ item: CopyItem) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: item.destination.path))?[.size] as? Int64 == item.file.size
    }

    // MARK: 집 인식

    /// 지금 하는 일이 카드 처리인지. 카드를 뺐을 때 멈추는 건 카드 처리뿐이다.
    @ObservationIgnored private var cardActivity = true
    /// "나중에"를 누르면 다음에 밖에서 집으로 돌아올 때까지 옮기기를 다시 묻지 않는다.
    @ObservationIgnored private var movePromptSnoozed = false
    /// 미룬 업로드가 실패하면 한 시간 동안 자동으로 다시 하지 않는다.
    @ObservationIgnored private var deferredFailedAt: Date?
    /// 집 처리(미룬 업로드, 옮기기 묻기)가 겹치지 않게 한다.
    @ObservationIgnored private var handlingHome = false

    func startHomeDetection() {
        refreshPendingCounts()
        let detector = HomeDetector(settings: settings)
        homeDetector = detector
        detector.start { [weak self] status in self?.homeChanged(status) }
        // 미뤄 둔 일이 있으면 15분마다 한 번 더 확인한다. 없으면 네트워크가 바뀔 때만 본다.
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(900))
                guard let self else { return }
                if self.stagedCount + self.deferredCount > 0 { self.homeDetector?.scheduleCheck(after: .zero) }
            }
        }
    }

    func recheckHome() {
        homeDetector?.scheduleCheck(after: .zero)
    }

    private func homeChanged(_ status: HomeStatus) {
        let wasHome = homeStatus.isHome
        homeStatus = status
        Log.write("home status: \(status)")
        if status.isAway { movePromptSnoozed = false }
        if status.isHome { restoreNASIfNeeded() }
        if status.isHome && (!wasHome || stagedCount + deferredCount > 0) {
            Task { await handleHome() }
        }
    }

    /// 밖이라 바꿔 둔 복사 위치를 집에서는 NAS로 되돌린다. 일하는 중에는 그대로 둔다.
    private func restoreNASIfNeeded() {
        guard switchedAwayFromNAS, !isBusy else { return }
        settings.lastCopyDestination = .nas
        switchedAwayFromNAS = false
    }

    /// 집에 오면 미뤄 둔 업로드를 먼저 하고, 그다음 NAS로 옮길지 묻는다. 옮기면 경로가 바뀌니 업로드가 먼저다.
    /// 다른 화면(카드 묻기, 결과)을 덮어쓰지 않는다.
    func handleHome() async {
        guard !handlingHome, isQuiet else { return }
        handlingHome = true
        defer { handlingHome = false }
        let recentlyFailed = deferredFailedAt.map { Date.now.timeIntervalSince($0) < 3600 } ?? false
        if settings.uploadEnabled && !pending.deferred.isEmpty && !recentlyFailed {
            await runDeferredUploads()
        }
        guard isQuiet, !movePromptSnoozed, settings.moveToNASAtHome else { return }
        let ready = readyStagedFolders()
        // 결과 화면이 떠 있으면 덮지 않는다. 닫으면 그때 묻는다(`dismiss`).
        guard !ready.isEmpty, !panelVisible || isIdle || Self.testAutoMove else { return }
        phase = .movePrompt(ready)
        panelVisible = true
        if Self.testAutoMove { confirmMove(ready) }
    }

    /// 아무 일도 안 하고, 사용자에게 뭔가를 묻고 있지도 않을 때.
    private var isQuiet: Bool {
        switch phase {
        case .idle, .finished, .nothingNew, .moveFinished, .cleanupFinished, .failed: true
        default: false
        }
    }

    private var isIdle: Bool { if case .idle = phase { true } else { false } }

    /// 테스트용: `--auto-move`면 묻지 않고 옮긴다.
    private static let testAutoMove = ProcessInfo.processInfo.arguments.contains("--auto-move")

    /// 옮길 수 있는 폴더. 드라이브가 꽂혀 있고 폴더에 파일이 있어야 한다.
    private func readyStagedFolders() -> [StagedFolder] {
        pending.movable.filter { folder in
            Self.isOnMountedVolume(folder.root) && !Self.files(in: folder.folderURL).isEmpty
        }
    }

    /// 같은 카드를 로컬 드라이브(NAS로 옮길 폴더)에도, NAS에도 복사한 경우의 교통정리.
    /// NAS 같은 날짜 폴더에 같은 파일이 이미 다 있으면, 아직 안 돌린 라이트룸 작업과 나중에 올릴 파일을 NAS 쪽으로 돌린다.
    /// 그래야 라이트룸에 같은 사진이 로컬, NAS 두 군데로 들어가지 않는다. 로컬 사본은 옮기기 때 해시로 확인한 뒤 휴지통으로 간다.
    func redirectStagedToNAS() {
        let nas = settings.destination(.nas)
        guard let volume = nas.mountedVolume else { return }
        let nasRoot = nas.root(onVolume: volume)
        for folder in pending.movable {
            let target = nasRoot.appending(path: folder.relative, directoryHint: .isDirectory)
            let onNAS = Dictionary(Self.files(in: target).map { ($0.url.lastPathComponent, $0.size) }) { first, _ in first }
            guard !onNAS.isEmpty else { continue }
            // 드라이브가 붙어 있으면 폴더의 파일 전부로, 아니면 작업과 미룬 업로드에 적힌 파일로 확인한다.
            let prefix = folder.folderURL.standardizedFileURL.path + "/"
            let local: [(name: String, size: Int64?)] = Self.isOnMountedVolume(folder.root)
                ? Self.files(in: folder.folderURL).map { ($0.url.lastPathComponent, $0.size) }
                : LightroomBridge.waitingFiles(in: folder.folderURL).map { ($0.lastPathComponent, nil) }
                    + pending.deferred.filter { $0.path.hasPrefix(prefix) }.map { (URL(filePath: $0.path).lastPathComponent, $0.size) }
            let covered = !local.isEmpty && local.allSatisfy { file in
                onNAS[file.name].map { size in file.size == nil || file.size == size } ?? false
            }
            guard covered else { continue }
            let jobs = LightroomBridge.waitingFiles(in: folder.folderURL).count
            let deferred = pending.deferred.count { $0.path.hasPrefix(prefix) }
            guard jobs + deferred > 0 else { continue }
            LightroomBridge.relocateJobs(from: folder.folderURL, to: target)
            pending.relocateDeferred(from: folder.folderURL, to: target)
            Log.write("staged \(folder.relative) is already on NAS; lightroom files=\(jobs) deferred=\(deferred) now point to \(target.path)")
        }
        refreshPendingCounts()
    }

    /// 메뉴바의 "NAS로 옮기기". 집이 아니어도 직접 고를 수 있다.
    func showMovePrompt() {
        guard isQuiet else { return }
        let ready = readyStagedFolders()
        guard !ready.isEmpty else { return }
        phase = .movePrompt(ready)
        panelVisible = true
    }

    /// 옮기기 묻기에서 "나중에".
    func snoozeMove() {
        movePromptSnoozed = true
        dismiss()
    }

    /// 밖이 아니거나 미루기를 껐으면 전부 지금 올린다. 복사 위치가 없으면 집에서 올릴 복사본이 없다.
    private var effectiveAwayUploadMode: AwayUploadMode {
        guard homeStatus.isAway && settings.deferUploadsWhenAway else { return .all }
        if awayUploadMode == .atHome && settings.lastCopyDestination == nil { return .all }
        return awayUploadMode
    }

    func refreshPendingCounts() {
        stagedCount = pending.movable.count
        deferredCount = pending.deferred.count
    }

    /// 복사된 파일이 들어간 날짜 폴더들. 루트 기준 상대 경로.
    private func stagedFolders(for progress: CopyProgress) -> [StagedFolder] {
        let rootPath = progress.root.standardizedFileURL.path + "/"
        let relatives = Set(progress.savedDestinations.compactMap { url -> String? in
            let folder = url.deletingLastPathComponent().standardizedFileURL.path
            guard folder.hasPrefix(rootPath) else { return nil }
            return String(folder.dropFirst(rootPath.count))
        })
        return relatives.sorted().map {
            StagedFolder(root: progress.root.standardizedFileURL.path, relative: $0, volumeName: progress.destinationName)
        }
    }

    /// `/Volumes/이름/…` 경로면 그 볼륨이 지금 붙어 있는지. 다른 경로는 붙어 있다고 본다.
    nonisolated private static func isOnMountedVolume(_ path: String) -> Bool {
        let parts = URL(filePath: path).standardizedFileURL.pathComponents
        guard parts.count >= 3, parts[1] == "Volumes" else { return true }
        let volume = "/Volumes/\(parts[2])"
        let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []
        return mounted.contains { $0.standardizedFileURL.path == volume }
    }

    // MARK: 미뤄 둔 업로드

    /// 밖에서 복사만 해 둔 파일을 집에서 올린다. 드라이브가 빠져 있으면 그 파일은 다음에 한다.
    func runDeferredUploads() async {
        guard isQuiet else { return }
        phase = .working(String(localized: "Getting ready…"))
        cardActivity = false
        defer { cardActivity = true }
        let available = pending.deferred.filter { Self.isOnMountedVolume($0.path) }
        let existing = available.filter { FileManager.default.fileExists(atPath: $0.path) }
        // 드라이브가 붙어 있는데도 없는 파일만 목록에서 뺀다.
        let gone = Set(available.map(\.path)).subtracting(existing.map(\.path))
        if !gone.isEmpty {
            Log.write("deferred uploads missing on mounted volume: \(gone.count)")
            pending.removeDeferred(paths: gone)
        }
        let files = existing.map(\.mediaFile)
        let toUpload = files.filter { !uploadLedger.keys.contains($0.ledgerKey) }
        let already = Set(files.map(\.url.path)).subtracting(toUpload.map(\.url.path))
        if !already.isEmpty { pending.removeDeferred(paths: already) }
        refreshPendingCounts()
        guard !toUpload.isEmpty else {
            phase = .idle
            return
        }

        let root = toUpload[0].url.deletingLastPathComponent()
        let card = CardVolume(url: root, name: "waiting-uploads", dcim: root)
        let summary = CardSummary(card: card, allFiles: toUpload, newFiles: toUpload, knownCount: 0, copiedKeys: [])
        pendingEnd = nil
        startLog(for: summary)
        log?.write("INFO", "deferred upload of \(toUpload.count) files")
        switch await runUpload(summary) {
        case .success(let progress):
            let done = toUpload.filter { uploadLedger.keys.contains($0.ledgerKey) }.map(\.url.path)
            pending.removeDeferred(paths: Set(done))
            if !progress.isEverythingUploaded { deferredFailedAt = .now }
            refreshPendingCounts()
            uploadLedger.save()
            finishLog("END deferred upload uploaded=\(progress.uploadedFiles)/\(progress.totalFiles)")
            phase = .finished(SessionReport(upload: progress, copy: nil, copyError: nil, lightroom: nil))
            panelVisible = true
        case .failure(let message):
            deferredFailedAt = .now
            fail(message)
        }
    }

    // MARK: NAS로 옮기기

    /// 로컬 드라이브에 받아 둔 폴더를 NAS로 옮긴다.
    func confirmMove(_ folders: [StagedFolder]) {
        guard case .movePrompt = phase else { return }
        phase = .working(String(localized: "Getting ready…"))
        work = Task { await runMove(folders) }
    }

    /// 순서: 점검 → NAS로 복사·검증(라이트룸 켠 채로) → 라이트룸 종료 → 카탈로그 백업 → 폴더 위치 수정
    /// → 원본이 검증한 그대로인지 다시 확인하고 휴지통으로 → 라이트룸 다시 실행.
    /// 카탈로그 수정을 못 한 폴더는 원본을 그대로 두고, 이번에 NAS에 새로 만든 사본만 치운다.
    private func runMove(_ requested: [StagedFolder]) async {
        pendingEnd = nil
        cardActivity = false
        defer { cardActivity = true }
        let log = SessionLog(cardName: "move-to-nas")
        self.log = log
        log.write("INFO", "app=Docking \(LogStore.appVersion) macOS=\(LogStore.systemVersion) move folders=\(requested.map(\.relative).joined(separator: ", "))")
        var report = MoveReport()
        let nas = settings.destination(.nas)

        // 1. NAS 연결.
        var nasVolume = nas.mountedVolume
        if nasVolume == nil, let url = nas.mountURL {
            phase = .working(String(localized: "Connecting to \(nas.volumeName)…"))
            nasVolume = await NASMounter.mount(url)
        }
        guard let nasVolume, pendingEnd == nil else {
            moveFailed(String(localized: "Couldn’t connect to \(nas.volumeName). Check that it’s turned on and connected, then try again."), report)
            return
        }
        let nasRoot = nas.root(onVolume: nasVolume)

        // 2. 점검. 드라이브가 빠졌거나 비어 있으면 빼고, 카탈로그로 옮길 수 없는 폴더도 미리 뺀다.
        phase = .working(String(localized: "Checking folders…"))
        var folders: [StagedFolder] = []
        var filesByFolder: [String: [MediaFile]] = [:]
        for folder in requested {
            let files = Self.files(in: folder.folderURL)
            guard Self.isOnMountedVolume(folder.root), !files.isEmpty else {
                log.write("WARN", "not ready (drive missing or empty) \(folder.relative)")
                continue
            }
            folders.append(folder)
            filesByFolder[folder.id] = files
        }
        let catalog = CatalogBackup.currentCatalog.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        if catalog == nil && LightroomBridge.isInstalled {
            // 카탈로그를 못 찾으면 사진이 거기 있는지 알 수 없다. 지우지 않는다.
            for folder in folders {
                report.skipped.append((folder.relative, String(localized: "Couldn’t find the Lightroom catalog. Move it in Lightroom instead.")))
                pending.block(folder, reason: String(localized: "Couldn’t find the Lightroom catalog. Move it in Lightroom instead."))
            }
            folders = []
        }
        if let catalog, !folders.isEmpty {
            let inspection = (try? await Self.inspect(catalog: catalog, folders: folders, targetRoot: nasRoot)) ?? [:]
            folders = folders.filter { folder in
                guard case .skipped(let reason) = inspection[folder.folderURL] ?? .skipped(String(localized: "Couldn’t read the Lightroom catalog.")) else { return true }
                report.skipped.append((folder.relative, reason))
                pending.block(folder, reason: reason)
                log.write("WARN", "skipped before copying \(folder.relative): \(reason)")
                return false
            }
        }
        guard !folders.isEmpty else {
            refreshPendingCounts()
            finishLog("END move nothing movable")
            phase = .moveFinished(report)
            panelVisible = true
            return
        }

        // 3. NAS의 같은 날짜 폴더로 복사하고 검증한다. 라이트룸은 아직 켜 둔다.
        var items: [CopyItem] = []
        for folder in folders {
            let target = nasRoot.appending(path: folder.relative, directoryHint: .isDirectory)
            items += (filesByFolder[folder.id] ?? []).map { CopyItem(file: $0, destination: target.appending(path: $0.url.lastPathComponent)) }
        }
        let allFiles = items.map(\.file)
        var progress = CopyProgress(kind: .nas, destinationName: nas.volumeName, root: nasRoot, files: allFiles)
        progress.isMove = true
        phase = .copying(progress)
        let filesByPath = Dictionary(allFiles.map { ($0.url.path, $0) }) { first, _ in first }
        var created: Set<URL> = []
        let job = CopyJob(items: items, verify: true)
        copyJob = job
        for await event in job.events {
            guard case .copying(var current) = phase else { continue }
            switch event {
            case .bytes(let count): current.addBytes(count)
            case .verifying(let path): current.verifyingName = URL(filePath: path).lastPathComponent
            case let .fileDone(path, destination, outcome):
                if let file = filesByPath[path] { current.record(file, destination: destination, outcome: outcome) }
                if case .copied = outcome { created.insert(destination) }
            case .finished: break
            }
            phase = .copying(current)
        }
        copyJob = nil
        guard case .copying(var copied) = phase else { return }
        copied.end = pendingEnd ?? .completed
        copied.finished = .now
        report.progress = copied
        logCopyResults(copied)
        let complete = pendingEnd == nil ? folders.filter { folder in
            (filesByFolder[folder.id] ?? []).allSatisfy { copied.destinationsBySource[$0.url.path] != nil }
        } : []
        for folder in folders where !complete.contains(folder) {
            log.write("WARN", "not moved (copy incomplete) \(folder.relative)")
        }

        // 4. 라이트룸을 끄고 카탈로그를 고친다.
        var outcomes: [URL: CatalogRelinker.Outcome] = [:]
        var lightroomWasRunning = false
        if !complete.isEmpty, let catalog {
            if LightroomBridge.isRunning {
                lightroomWasRunning = true
                phase = .working(String(localized: "Quitting Lightroom…"))
                guard await quitLightroom() else {
                    for folder in complete { report.skipped.append((folder.relative, String(localized: "Lightroom didn’t quit. If Lightroom asks about running tasks, choose Quit, then try again."))) }
                    removeCreated(created, in: complete, nasRoot: nasRoot)
                    moveFailed(String(localized: "Lightroom didn’t quit. If Lightroom asks about running tasks, choose Quit, then try again."), report)
                    return
                }
            }
            phase = .working(String(localized: "Updating the Lightroom catalog…"))
            outcomes = await relinkCatalog(catalog, folders: complete, nasRoot: nasRoot, report: &report)
            if lightroomWasRunning { relaunchLightroom() }
        } else {
            for folder in complete { outcomes[folder.folderURL] = .notInCatalog }
        }

        // 5. 결과에 따라 원본을 휴지통으로 보내거나 그대로 둔다.
        for folder in complete {
            let outcome = outcomes[folder.folderURL] ?? .skipped(String(localized: "Couldn’t update the catalog."))
            let verified = Set((filesByFolder[folder.id] ?? []).map(\.url.standardizedFileURL.path))
            switch outcome {
            case .movable, .notInCatalog:
                let target = nasRoot.appending(path: folder.relative, directoryHint: .isDirectory)
                // 휴지통 직전에 다시 훑는다. 검증한 파일과 정확히 같아야 보낸다.
                let now = Set(Self.allFiles(in: folder.folderURL).map(\.standardizedFileURL.path))
                guard now == verified else {
                    let reason = String(localized: "New files appeared in this folder, so the original was kept.")
                    report.skipped.append((folder.relative, reason))
                    log.write("WARN", "kept \(folder.relative): files changed")
                    continue
                }
                // NAS 연결이 중간에 다시 붙으면 복사한 파일이 사라질 수 있다. 원본을 보내기 직전에 NAS에 다 있는지 다시 본다.
                let missing = (filesByFolder[folder.id] ?? []).filter {
                    !Self.isThere(CopyItem(file: $0, destination: target.appending(path: $0.url.lastPathComponent)))
                }
                guard missing.isEmpty else {
                    let reason = String(localized: "Some files aren’t on the NAS, so the original was kept. Try moving again.")
                    report.skipped.append((folder.relative, reason))
                    log.write("WARN", "kept \(folder.relative): missing on NAS \(missing.map(\.url.lastPathComponent).joined(separator: ", "))")
                    continue
                }
                // NAS에 있다고 기록하고, 원래 드라이브에 있다는 기록은 지운다(파일이 더는 거기 없다).
                let source = CopyDestination(volumeName: folder.volumeName,
                                             subpath: Self.subpath(of: folder.root), mountURL: nil)
                for file in filesByFolder[folder.id] ?? [] {
                    copyLedger.add(CardSummary.copyKey(settings.destination(.nas), file))
                }
                copyLedger.remove((filesByFolder[folder.id] ?? []).map { CardSummary.copyKey(source, $0) })
                pending.relocateDeferred(from: folder.folderURL, to: target)
                LightroomBridge.relocateJobs(from: folder.folderURL, to: target)
                do {
                    try FileManager.default.trashItem(at: folder.folderURL, resultingItemURL: nil)
                    Self.trashIfEmpty(folder.folderURL.deletingLastPathComponent(), stopAt: URL(filePath: folder.root))
                    pending.removeStaged(folder)
                    report.moved.append(folder.relative)
                    log.write("INFO", "moved \(folder.relative) catalog=\(outcome)")
                } catch {
                    report.skipped.append((folder.relative, String(localized: "Moved, but the original couldn’t be moved to the Trash: \(error.localizedDescription)")))
                    pending.removeStaged(folder)
                    log.write("WARN", "couldn’t trash \(folder.folderURL.path): \(error.localizedDescription)")
                }
            case .skipped(let reason):
                pending.block(folder, reason: reason)
                report.skipped.append((folder.relative, reason))
                removeCreated(created, in: [folder], nasRoot: nasRoot)
                log.write("WARN", "skipped \(folder.relative): \(reason)")
            }
        }
        copyLedger.save()
        refreshPendingCounts()
        finishLog("END move moved=\(report.moved.count) skipped=\(report.skipped.count)")
        phase = .moveFinished(report)
        panelVisible = true
    }

    @concurrent
    nonisolated private static func inspect(catalog: URL, folders: [StagedFolder], targetRoot: URL) async throws -> [URL: CatalogRelinker.Outcome] {
        try CatalogRelinker.inspect(catalog: catalog, folders: folders, targetRoot: targetRoot)
    }

    @concurrent
    nonisolated private static func relink(catalog: URL, folders: [StagedFolder], targetRoot: URL) async throws -> ([URL: CatalogRelinker.Outcome], Bool) {
        let outcomes = try CatalogRelinker.move(catalog: catalog, folders: folders, targetRoot: targetRoot)
        return (outcomes, CatalogRelinker.quickCheck(catalog: catalog))
    }

    /// 카탈로그를 백업하고 폴더 위치를 고친다. 검사가 실패하면 백업으로 되돌리고 모든 폴더를 건너뛴다.
    private func relinkCatalog(_ catalog: URL, folders: [StagedFolder], nasRoot: URL, report: inout MoveReport) async -> [URL: CatalogRelinker.Outcome] {
        let skipAll = { (reason: String) -> [URL: CatalogRelinker.Outcome] in
            Dictionary(uniqueKeysWithValues: folders.map { ($0.folderURL, CatalogRelinker.Outcome.skipped(reason)) })
        }
        guard !CatalogBackup.isLocked(catalog) else { return skipAll(String(localized: "Lightroom still has the catalog open.")) }
        do {
            let backup = try await CatalogBackup.make(of: catalog)
            report.catalogBackup = backup
            log?.write("INFO", "catalog backup \(backup.path)")
            let (outcomes, healthy) = try await Self.relink(catalog: catalog, folders: folders, targetRoot: nasRoot)
            guard healthy else {
                try await CatalogBackup.restore(backup, to: catalog)
                log?.write("ERROR", "catalog check failed, restored backup")
                return skipAll(String(localized: "The catalog check failed, so the backup was restored."))
            }
            return outcomes
        } catch {
            log?.write("ERROR", "catalog relink failed: \(error)")
            return skipAll(String(localized: "Couldn’t update the catalog: \(String(describing: error))"))
        }
    }

    /// 라이트룸에 종료를 요청하고 기다린다. "실행 중인 작업" 창이 뜨면 사용자가 눌러야 해서 5분까지 기다린다.
    private func quitLightroom() async -> Bool {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: LightroomBridge.bundleID) { app.terminate() }
        let clock = ContinuousClock()
        let start = clock.now
        while LightroomBridge.isRunning && clock.now - start < .seconds(300) {
            guard (try? await Task.sleep(for: .seconds(1))) != nil else { return false }
        }
        guard !LightroomBridge.isRunning else { return false }
        // 카탈로그 잠금이 풀릴 때까지 잠깐 더 기다린다.
        if let catalog = CatalogBackup.currentCatalog {
            for _ in 0..<20 where CatalogBackup.isLocked(catalog) {
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        log?.write("INFO", "lightroom quit")
        return true
    }

    private func relaunchLightroom() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: LightroomBridge.bundleID) {
            NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        }
    }

    /// 옮기기를 못 한 폴더에 대해, 이번에 NAS에 새로 만든 사본만 휴지통으로 보낸다. 원래 있던 파일은 건드리지 않는다.
    private func removeCreated(_ created: Set<URL>, in folders: [StagedFolder], nasRoot: URL) {
        for folder in folders {
            let target = nasRoot.appending(path: folder.relative, directoryHint: .isDirectory).standardizedFileURL.path + "/"
            for url in created where url.standardizedFileURL.path.hasPrefix(target) {
                try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
            }
        }
    }

    private func moveFailed(_ message: String, _ report: MoveReport) {
        var report = report
        report.error = message
        log?.write("ERROR", message)
        finishLog("END move failed")
        phase = .moveFinished(report)
        panelVisible = true
    }

    /// `/Volumes/이름/Photos/dslr` → `Photos/dslr`.
    nonisolated private static func subpath(of root: String) -> String {
        let parts = URL(filePath: root).standardizedFileURL.pathComponents
        guard parts.count > 3, parts[1] == "Volumes" else { return "" }
        return parts.dropFirst(3).joined(separator: "/")
    }

    /// 비어 있는 연도 폴더 같은 상위 폴더를 정리한다. 복사 위치 루트는 남긴다.
    nonisolated private static func trashIfEmpty(_ folder: URL, stopAt root: URL) {
        let fm = FileManager.default
        guard folder.standardizedFileURL.path != root.standardizedFileURL.path,
              folder.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path + "/") else { return }
        let visible = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }
        guard visible.isEmpty else { return }
        try? fm.trashItem(at: folder, resultingItemURL: nil)
    }

    /// 폴더 바로 안의 일반 파일(숨김 파일 제외). 옮길 대상이다.
    nonisolated private static func files(in folder: URL) -> [MediaFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { return nil }
            return MediaFile(url: url, size: Int64(values.fileSize ?? 0), modified: values.contentModificationDate ?? .distantPast,
                             kind: MediaKind(pathExtension: url.pathExtension))
        }.sorted { $0.url.path < $1.url.path }
    }

    /// 휴지통에 보내기 전 확인용. 하위 폴더까지 훑고, macOS가 만드는 ._ 파일과 .DS_Store만 뺀다.
    /// 하위 폴더나 숨김 파일이 있으면 검증한 목록과 달라져서 원본을 지키게 된다.
    nonisolated private static func allFiles(in folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey]
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { return [] }
        var result: [URL] = []
        while let url = enumerator.nextObject() as? URL {
            let name = url.lastPathComponent
            if name == ".DS_Store" || name.hasPrefix("._") { continue }
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true {
                result.append(url.appending(path: ".subfolder"))
            } else {
                result.append(url)
            }
        }
        return result
    }

    // MARK: 라이트룸

    /// 복사한 파일을 라이트룸에 등록한다. 라이트룸이 꺼져 있으면 작업을 남겨 두고, 켜지면 처리한다.
    private func runLightroom(_ files: [URL], root: URL) async -> LightroomResult {
        inLightroomStep = true
        defer { inLightroomStep = false }
        // 이전 가져오기 설정이 파일을 옮기거나 다른 데로 복사하게 돼 있으면, 창 없이 가져오지 않는다.
        let preferences = LightroomImportSettings.fromPreferences()
        let catalog = LightroomImportSettings.fromCatalog()
        let safe = preferences.isSafe(forCopyRoot: root) && (catalog?.isSafe(forCopyRoot: root) ?? false)
        log?.write("INFO", "lightroom import settings prefs: \(preferences.summary)")
        log?.write("INFO", "lightroom import settings catalog: \(catalog?.summary ?? "unreadable")")
        if !safe { log?.write("WARN", "lightroom import settings would move or copy files; opening the import window instead") }
        let job = LightroomJob(copiedFiles: files, mode: safe ? .auto : .ui)
        do {
            try LightroomBridge.write(job)
        } catch {
            log?.write("ERROR", "lightroom job write failed: \(error.localizedDescription)")
            return LightroomResult(state: .timedOut, errors: [error.localizedDescription])
        }
        log?.write("INFO", "lightroom job=\(job.id) folders=\(job.folders.count) files=\(job.files.count)")
        guard LightroomBridge.isRunning else {
            log?.write("INFO", "lightroom not running, queued")
            return LightroomResult(state: .queued, expected: job.files.count, folderCount: job.folders.count)
        }
        phase = .working(String(localized: "Adding to Lightroom…"))
        LightroomBridge.send(job)
        // 플러그인은 가져오기가 계속 진행되는 동안 기다려서, 폴더 하나라도 작업 전체 상한(1시간)까지 걸릴 수 있다.
        let timeout = Duration.seconds(3700)
        let result = await LightroomBridge.waitForResult(job, timeout: timeout) { [weak self] partial in
            self?.phase = .working(String(localized: "Adding to Lightroom… (\(partial.foldersDone) of \(partial.folderCount) folders)"))
        }
        if let raw = try? String(contentsOf: LightroomBridge.resultURL(for: job), encoding: .utf8) {
            for line in raw.split(separator: "\n") { log?.write("INFO", "lightroom plugin: \(line)") }
        }
        for path in result.added { log?.write("WARN", "lightroom added directly (RAW+JPEG not paired) \(path)") }
        for path in result.missing { log?.write("FAIL", "lightroom \(path) — not in catalog") }
        for error in result.errors { log?.write("ERROR", "lightroom \(error)") }
        log?.write(result.isComplete ? "INFO" : "WARN", "lightroom state=\(result.state) registered=\(result.registered)/\(result.expected)")
        return result
    }

    /// 라이트룸이 켜지면 대기 중인 작업을 처리하게 알린다. 카탈로그가 열릴 시간을 주고,
    /// 아직 시작도 안 된 작업이 남아 있을 때만 다시 알린다(플러그인은 작업을 하나씩 차례로 돌린다).
    func lightroomLaunched() {
        lightroomRunning = true
        redirectStagedToNAS()
        guard LightroomBridge.hasUnstartedJobs else { return }
        Task {
            try? await Task.sleep(for: .seconds(25))
            for _ in 0..<5 {
                guard LightroomBridge.isRunning, LightroomBridge.hasUnstartedJobs else { break }
                LightroomBridge.send(nil)
                try? await Task.sleep(for: .seconds(30))
            }
            Log.write("lightroom waiting jobs after launch: \(LightroomBridge.waitingJobCount)")
        }
    }

    func lightroomTerminated() {
        lightroomRunning = false
        // 꺼진 틈에 플러그인을 최신으로 맞춘다.
        if !LightroomBridge.isPluginCurrent { LightroomBridge.installPlugin() }
    }

    func setLightroomEnabled(_ enabled: Bool) {
        settings.lightroomEnabled = enabled
    }

    // MARK: 카드 비우기

    /// 카드 비우기 전에 확인하는 중. 이때 카드를 빼면 그냥 닫는다.
    @ObservationIgnored private var checkingCleanup = false
    /// 포맷 중에는 카드가 빠졌다가 다시 붙는다.
    @ObservationIgnored private var formatting = false
    /// 포맷하고 나면 DCIM이 없어서 카드로 안 잡힌다. "카드 꺼내기"가 이 경로를 쓴다.
    private(set) var cleanedCardURL: URL?
    /// 마지막으로 처리한 카드 내용. 결과 화면의 "포맷" 버튼이 쓴다.
    @ObservationIgnored private(set) var lastSummary: CardSummary?

    /// 이 파일들을 그곳에 마지막으로 복사한 시각. 시각을 남기기 전에 복사한 것뿐이면 nil.
    func lastCopied(_ files: [MediaFile], to destination: CopyDestination) -> Date? {
        files.compactMap { copyLedger.dates[CardSummary.copyKey(destination, $0)] }.max()
    }

    /// 결과 화면의 "포맷" 버튼을 막는 이유. 기록만 보고 빠르게 정한다. 누르면 실제 파일로 다시 확인한다.
    func cleanupBlocker(for files: [MediaFile]) -> String? {
        if settings.uploadEnabled {
            let notUploaded = files.count { $0.kind.isUploadable && !uploadLedger.keys.contains($0.ledgerKey) }
            if notUploaded > 0 { return String(localized: "^[\(notUploaded) file](inflect: true) not uploaded to Google Photos") }
        }
        let destinations = CopyDestinationKind.allCases.map { settings.destination($0) }
        let notCopied = files.count { file in !destinations.contains { copyLedger.keys.contains(CardSummary.copyKey($0, file)) } }
        if notCopied > 0 { return String(localized: "^[\(notCopied) file](inflect: true) not copied") }
        return nil
    }

    /// "포맷"을 누르면 카드를 다시 훑고, 복사한 곳에 파일이 진짜 있는지 본다.
    func prepareCleanup() {
        guard let card = presentCard, !isBusy else { return }
        guard let disk = CardDisk.info(for: card.url) else {
            phase = .failed(String(localized: "Couldn’t read the card. Eject it, insert it again, then try again."))
            return
        }
        checkingCleanup = true
        phase = .working(String(localized: "Checking copies…"))
        panelVisible = true
        let options = settings.scanOptions(uploadedKeys: uploadLedger.keys, copiedKeys: copyLedger.keys)
        let requireUpload = settings.uploadEnabled
        work = Task {
            defer { checkingCleanup = false }
            let summary = await CardScanner.scan(card, options: options)
            guard !Task.isCancelled else { return }
            // NAS에 복사한 파일이 있는데 NAS가 안 붙어 있으면 붙여 본다.
            let nas = settings.destination(.nas)
            if nas.mountedVolume == nil, let mountURL = nas.mountURL,
               summary.allFiles.contains(where: { options.copiedKeys.contains(CardSummary.copyKey(nas, $0)) }) {
                phase = .working(String(localized: "Connecting to \(nas.volumeName)…"))
                _ = await NASMounter.mount(mountURL)
                guard !Task.isCancelled else { return }
                phase = .working(String(localized: "Checking copies…"))
            }
            let destinations = CopyDestinationKind.allCases.map { settings.destination($0) }
            let check = await CardCleanup.check(summary, disk: disk, uploadedKeys: options.uploadedKeys, copiedKeys: options.copiedKeys,
                                                destinations: destinations, requireUpload: requireUpload)
            guard !Task.isCancelled else { return }
            Log.write("cleanup check card=\(card.url.path) verified=\(check.verified.count) blockers=\(check.blockers) extras=\(check.extras.map { "\($0.name)=\($0.bytes)" }) leftovers=\(check.leftovers.count)")
            phase = .cleanupPrompt(check)
        }
    }

    func confirmCleanup(_ check: CardCheck, mode: CardCleanupMode) {
        guard case .cleanupPrompt = phase, check.canClean else { return }
        let log = SessionLog(cardName: check.card.name)
        self.log = log
        log.write("INFO", "cleanup mode=\(mode) card=\(check.card.url.path) device=\(check.disk.bsdName) bytes=\(check.disk.bytes) newName=\(check.newName)")
        log.write("INFO", "verified=\(check.verified.count) bytes=\(check.verifiedBytes) leftovers=\(check.leftovers.count) leftoverBytes=\(check.leftoverBytes)")
        for extra in check.extras { log.write("INFO", "other \(extra.name) bytes=\(extra.bytes)") }
        for url in check.leftovers { log.write("INFO", "leftover \(url.path)") }
        if mode == .format { formatting = true }
        phase = .working(mode == .format ? String(localized: "Formatting the card…") : String(localized: "Deleting camera files…"))
        work = Task {
            var report = CleanupReport(mode: mode, cardName: check.newName)
            switch mode {
            case .format:
                do {
                    try await CardDisk.format(bsdName: check.disk.bsdName, name: check.newName)
                    report.deleted = check.verified.count
                } catch {
                    report.error = if let app = (error as? CardDisk.Failure)?.blockingApp {
                        String(localized: "\(app) is using the card, so it couldn’t be formatted. Quit \(app), then try again.")
                    } else {
                        String(localized: "Couldn’t format the card. Quit any apps using the card, then try again.")
                    }
                    log.write("ERROR", "format: \(error.localizedDescription)")
                }
                formatting = false
            case .cameraFilesOnly:
                let result = await CardCleanup.deleteCameraFiles(check.verified)
                report.deleted = result.deleted
                report.failures = result.failed
                for file in check.verified where !result.failed.contains(where: { $0.path == file.url.path }) {
                    log.write("OK", "deleted \(file.url.path)")
                }
                for failure in result.failed { log.write("FAIL", "delete \(failure.path) — \(failure.error)") }
                if check.card.name != check.newName {
                    do {
                        try await CardDisk.rename(bsdName: check.disk.bsdName, to: check.newName)
                    } catch {
                        report.error = String(localized: "Camera files were deleted, but the card couldn’t be renamed to \(check.newName).")
                        log.write("ERROR", "rename: \(error.localizedDescription)")
                    }
                }
            }
            cleanedCardURL = CardDisk.mountURL(bsdName: check.disk.bsdName)
            if let url = cleanedCardURL { presentCard = CardWatcher.inspect(url) }
            finishLog("END cleanup \(report.isEverythingDone ? "done" : "needs attention") deleted=\(report.deleted) failures=\(report.failures.count)")
            phase = .cleanupFinished(report)
            panelVisible = true
        }
    }

    // MARK: 중지

    func cancelUpload() {
        stop(as: .stopped)
    }

    private func stop(as end: UploadEnd) {
        pendingEnd = end
        switch phase {
        case .uploading(var progress):
            progress.stopping = true
            phase = .uploading(progress)
            upload?.cancel()
        case .copying(var progress):
            progress.stopping = true
            phase = .copying(progress)
            copyJob?.cancel()
        case .working where checkingCleanup:
            // 포맷 전 확인은 멈추면 그냥 닫는다. 남길 결과가 없다.
            work?.cancel()
            checkingCleanup = false
            pendingEnd = nil
            phase = .idle
            panelVisible = false
        default:
            work?.cancel()
        }
    }

    /// 앱을 끌 때. 처리한 기록을 디스크에 남기고 하던 일을 멈춘다.
    func prepareForQuit() {
        uploadLedger.save()
        copyLedger.save()
        upload?.cancel()
        copyJob?.cancel()
    }

    // MARK: 묻기 화면 선택

    func setUploadEnabled(_ enabled: Bool) {
        settings.uploadEnabled = enabled
    }

    /// 밖이라 복사 위치를 NAS에서 로컬 드라이브로 바꿔 둔 상태인지. 묻기 화면에서 눈에 띄게 알린다.
    var copyDestinationSwitchedAway: Bool {
        switchedAwayFromNAS && settings.lastCopyDestination == .drive2
    }

    func setCopyDestination(_ kind: CopyDestinationKind?) {
        settings.lastCopyDestination = kind
    }

    func dismiss() {
        let wasResult: Bool = switch phase {
        case .finished, .moveFinished, .cleanupFinished, .failed: true
        default: false
        }
        if !isBusy { phase = .idle }
        panelVisible = false
        // 집에서 결과 화면을 닫았는데 옮길 폴더가 남아 있으면 이어서 묻는다.
        if wasResult && homeStatus.isHome && stagedCount > 0 && !movePromptSnoozed {
            Task { await handleHome() }
        }
    }

    func ejectCard() {
        guard let url = presentCard?.url ?? cleanedCardURL else { return }
        cleanedCardURL = nil
        dismiss()
        Task.detached {
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: url)
            } catch {
                Log.write("eject failed: \(error.localizedDescription)")
            }
        }
    }

    func openLogs() {
        NSWorkspace.shared.open(AppPaths.logs)
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
