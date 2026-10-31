import AppKit
import DiskArbitration

/// 볼륨 마운트를 지켜보다가 카드만 골라서 알려 준다. 내장 SD 슬롯 카드와 USB로 붙인 카메라(DJI 등)·카드 리더를 받는다.
final class CardWatcher {
    private var observers: [NSObjectProtocol] = []

    init(onEvent: @escaping @MainActor @Sendable (CardEvent) -> Void) {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { note in
            guard let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
            MainActor.assumeIsolated {
                Log.write("mounted \(url.path)")
                if let card = CardWatcher.inspect(url) { onEvent(.inserted(card)) }
            }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { note in
            guard let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
            MainActor.assumeIsolated { onEvent(.removed(url)) }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didRenameVolumeNotification, object: nil, queue: .main) { note in
            guard let old = note.userInfo?[NSWorkspace.oldVolumeURLUserInfoKey] as? URL,
                  let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
            MainActor.assumeIsolated { onEvent(.renamed(from: old, to: CardWatcher.inspect(url))) }
        })
    }

    isolated deinit {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    }

    static func currentCards() -> [CardVolume] {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap(inspect)
    }

    static func inspect(_ url: URL) -> CardVolume? {
        guard isCardDevice(url) else { return nil }
        let dcim = url.appending(path: "DCIM", directoryHint: .isDirectory)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dcim.path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
        return CardVolume(url: url, name: url.lastPathComponent, dcim: dcim)
    }

    /// 내장 SD 카드 리더는 DiskArbitration에서 프로토콜이 "Secure Digital"로 나온다.
    /// USB로 붙인 카메라와 카드 리더는 "USB"에 빼는 매체(removable)로 나온다. 외장 SSD·HDD는 고정 매체라서 안 받는다.
    private static func isCardDevice(_ url: URL) -> Bool {
        guard let description = diskDescription(url) else { return false }
        switch description[kDADiskDescriptionDeviceProtocolKey] as? String {
        case "Secure Digital": return true
        case "USB": return description[kDADiskDescriptionMediaRemovableKey] as? Bool == true
        default: return false
        }
    }

    /// 내장 SD 슬롯에 꽂힌 카드인지. USB 카메라는 카메라가 붙인 이름을 그대로 두려고 따로 본다.
    static func isSDSlot(_ url: URL) -> Bool {
        diskDescription(url)?[kDADiskDescriptionDeviceProtocolKey] as? String == "Secure Digital"
    }

    private static func diskDescription(_ url: URL) -> [CFString: Any]? {
        guard let session = DASessionCreate(kCFAllocatorDefault),
              let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL) else { return nil }
        return DADiskCopyDescription(disk) as? [CFString: Any]
    }
}
