import Foundation

/// slog 텍스트 형식(`key=value`, 공백이 있으면 `key="..."`)에서 값을 꺼낸다.
nonisolated enum Logfmt {
    static func value(_ key: String, in line: String) -> String? {
        let range = line.range(of: " \(key)=") ?? (line.hasPrefix("\(key)=") ? line.range(of: "\(key)=") : nil)
        guard let range else { return nil }
        let rest = line[range.upperBound...]
        guard rest.first == "\"" else { return String(rest.prefix { $0 != " " }) }
        var value = ""
        var escaped = false
        for character in rest.dropFirst() {
            if escaped {
                value.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "\"" {
                break
            } else {
                value.append(character)
            }
        }
        return value
    }
}
