import Foundation
import ImageIO

/// 날짜 폴더를 정할 촬영 날짜. 사진은 EXIF, 그다음 파일 이름에 적힌 촬영 시각, 없으면 수정 시각을 쓴다.
/// 동영상 수정 시각은 녹화가 끝난 시각이라 자정을 넘기면 다음 날이 된다. DJI·Insta360은 이름에 시작 시각을 적는다.
/// 카메라는 FAT 카드에 현지 시각을 그대로 적으니 시간대 변환은 하지 않는다.
nonisolated enum CaptureDate {
    /// "2026-10-14" 같은 날짜와 "2026" 같은 연도.
    struct Day: Hashable, Sendable {
        let year: String
        let day: String
        /// EXIF나 파일 이름에서 읽었으면 true, 수정 시각이면 false.
        let fromMetadata: Bool
    }

    static func day(for file: MediaFile) -> Day {
        if file.kind == .photo || file.kind == .raw, let exif = exifDay(file.url) {
            return exif
        }
        if let named = nameDay(file.url.lastPathComponent) {
            return named
        }
        return day(from: file.modified)
    }

    private static func exifDay(_ url: URL) -> Day? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let original = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        // "2026:10:14 21:39:04". 시계를 안 맞춘 카메라는 0000:00:00을 적으니 그런 값은 버린다.
        let parts = original.prefix(10).split(separator: ":")
        guard parts.count == 3, let year = Int(parts[0]), year >= 1990,
              let month = Int(parts[1]), (1...12).contains(month),
              let day = Int(parts[2]), (1...31).contains(day) else { return nil }
        return Day(year: String(parts[0]), day: "\(parts[0])-\(parts[1])-\(parts[2])", fromMetadata: true)
    }

    /// `DJI_20261006211742_0001_D.MP4`, `CAM_20261006211742_0001_D.OSV`(Osmo 360),
    /// `VID_20261006_211742_00_001.insv`(Insta360) 같은 이름에서 날짜를 읽는다.
    static func nameDay(_ name: String) -> Day? {
        guard let match = name.firstMatch(of: /^(?:DJI|CAM|VID|IMG|LRV)_(\d{4})(\d{2})(\d{2})_?\d{6}/),
              let year = Int(match.1), (1990...2100).contains(year),
              let month = Int(match.2), (1...12).contains(month),
              let day = Int(match.3), (1...31).contains(day) else { return nil }
        return Day(year: String(match.1), day: "\(match.1)-\(match.2)-\(match.3)", fromMetadata: true)
    }

    private static func day(from date: Date) -> Day {
        let components = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        let year = pad(components.year ?? 1970, 4)
        return Day(year: year, day: "\(year)-\(pad(components.month ?? 1, 2))-\(pad(components.day ?? 1, 2))", fromMetadata: false)
    }

    private static func pad(_ value: Int, _ width: Int) -> String {
        let text = String(value)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }
}
