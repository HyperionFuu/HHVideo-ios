import Foundation

/// 极简 JSON 取值器：用 "data.items" 这样的点路径在字典 / 数组里取值。
/// 数组下标直接写数字，例如 "data.items.0.title"。
enum JsonPath {

    static func resolve(_ path: String, in object: Any?) -> Any? {
        guard let object = object else { return nil }
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return object }
        var current: Any? = object
        for seg in trimmed.split(separator: ".").map(String.init) {
            guard let node = current else { return nil }
            if let dict = node as? [String: Any] {
                current = dict[seg]
            } else if let arr = node as? [Any] {
                guard let idx = Int(seg), idx >= 0, idx < arr.count else { return nil }
                current = arr[idx]
            } else {
                return nil
            }
        }
        return current
    }

    static func string(_ path: String, in object: Any?, default def: String = "") -> String {
        let value = resolve(path, in: object)
        switch value {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        case let d as Double: return String(d)
        case let i as Int: return String(i)
        default: return def
        }
    }

    static func int(_ path: String, in object: Any?, default def: Int = 0) -> Int {
        let value = resolve(path, in: object)
        switch value {
        case let i as Int: return i
        case let d as Double: return Int(d)
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s) ?? def
        default: return def
        }
    }

    static func double(_ path: String, in object: Any?, default def: Double = 0) -> Double {
        let value = resolve(path, in: object)
        switch value {
        case let d as Double: return d
        case let i as Int: return Double(i)
        case let n as NSNumber: return n.doubleValue
        case let s as String: return Double(s) ?? def
        default: return def
        }
    }

    static func array(_ path: String, in object: Any?) -> [Any] {
        if let arr = resolve(path, in: object) as? [Any] { return arr }
        return []
    }

    static func stringArray(_ path: String, in object: Any?) -> [String] {
        guard let raw = resolve(path, in: object) as? [Any] else { return [] }
        var out: [String] = []
        for item in raw {
            let s = plain(item)
            if !s.isEmpty { out.append(s) }
        }
        return out
    }

    /// 把任意标量转成字符串
    static func plain(_ value: Any?) -> String {
        switch value {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        case let i as Int: return String(i)
        case let d as Double: return String(d)
        default: return ""
        }
    }
}