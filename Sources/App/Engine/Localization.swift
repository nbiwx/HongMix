import Foundation

/// App language. Korean is the source language (strings in code); English comes from Resources/en.json,
/// Simplified Chinese from Resources/zh.json (same Korean keys).
/// Switchable at runtime from Settings › General — views rebuild, no restart needed.
enum AppLanguage: String, CaseIterable, Identifiable {
    case ko, en, zh
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ko: return L("한국어")
        case .en: return "English"
        case .zh: return "简体中文"
        }
    }

    static let defaultsKey = "appLanguage"

    /// Value written to "AppleLanguages" so macOS's own menus (Edit / Window / Services / open panels) match.
    var systemCode: String { self == .zh ? "zh-Hans" : rawValue }

    /// Current language (UserDefaults; first launch follows the Mac's language).
    static var current: AppLanguage = {
        if let s = UserDefaults.standard.string(forKey: defaultsKey), let l = AppLanguage(rawValue: s) { return l }
        // First launch: follow the Mac's language list (Korean → ko, Chinese → zh, otherwise English).
        let prefs = Locale.preferredLanguages
        if prefs.contains(where: { $0.hasPrefix("ko") }) { return .ko }
        if prefs.contains(where: { $0.hasPrefix("zh") }) { return .zh }
        return .en
    }()

    static func set(_ l: AppLanguage) {
        current = l
        UserDefaults.standard.set(l.rawValue, forKey: defaultsKey)
        syncSystemLanguage()
        // 2.9.0: strings the engine composed earlier (remote-control status) follow the new language
        NotificationCenter.default.post(name: .hongMixLanguageChanged, object: nil)
    }

    /// macOS's own parts of the app (Edit / Window / Services menus, open & save panels) follow
    /// "AppleLanguages"; keep it on the HongMix language so they match the rest (from the next launch).
    static func syncSystemLanguage() {
        let d = UserDefaults.standard
        if (d.array(forKey: "AppleLanguages") as? [String])?.first != current.systemCode {
            d.set([current.systemCode], forKey: "AppleLanguages")
        }
    }

    private static func loadTable(_ name: String) -> [String: String] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let d = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return d
    }

    static let english: [String: String] = loadTable("en")
    static let chinese: [String: String] = loadTable("zh")
    /// Hard-coded English terms (English in every language; e.g. "CUT", "Quick Play") → Chinese.
    static let chineseHardcoded: [String: String] = loadTable("zh-hardcoded")

    static func table(_ l: AppLanguage) -> [String: String] {
        switch l {
        case .en: return english
        case .zh: return chinese
        case .ko: return [:]
        }
    }
}

extension AppLanguage {
    /// Status text that may come from the C core in Korean ("재생", "SRT 연결 실패: …"): translated when
    /// HongMix is in English or Chinese; text that is already English is left alone.
    static func localizedStatus(_ s: String) -> String {
        guard current != .ko, s.unicodeScalars.contains(where: { (0xAC00...0xD7A3).contains($0.value) }) else { return s }
        if s.contains("\n") { return s.split(separator: "\n").map { L(String($0)) }.joined(separator: "\n") }   // 2.9.5: message + raw
        return L(s)
    }
    /// Default names HongMix gives an input of this kind, in Korean (key = the en.json key). A name still equal to
    /// one of them — in Korean or English, optionally with a short " 2" number — was left as HongMix named it, so it
    /// follows the HongMix language (3.0.1: "기본 하단 자막" stayed after switching to English). Only the kind's own
    /// defaults count, so a video the operator called "Clock" keeps its name.
    static func defaultNameKeys(kind: InputKind, template: TitleTemplate?) -> [String] {
        var keys = [kind.labelKey]
        if kind == .title { keys += [template?.labelKey, "실시간 자막"].compactMap { $0 } }
        if kind == .color { keys += ["A/V 싱크 측정", "테스트 신호"] }
        return keys.filter { k in k.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) } }
    }

    /// `name` in the current language when it is an untouched default name of that input; nil otherwise.
    static func localizedDefaultName(_ name: String, kind: InputKind, template: TitleTemplate?) -> String? {
        var base = name, suffix = ""
        if let r = name.range(of: #" [0-9]{1,2}$"#, options: .regularExpression) {
            base = String(name[..<r.lowerBound]); suffix = String(name[r])
        }
        for k in defaultNameKeys(kind: kind, template: template) {
            guard let en = english[k] else { continue }
            let zh = chinese[k]
            var known = [k, en]
            if let z = zh { known.append(z) }
            if known.contains(base) {
                let want: String
                switch current {
                case .ko: want = k
                case .en: want = en
                case .zh: want = zh ?? en
                }
                let out = want + suffix
                return out == name ? nil : out
            }
        }
        return nil
    }

    /// The caption label left at its default ("AI 자막" / "AI Captions") follows the HongMix language.
    static func captionLabel(_ s: String) -> String {
        s == "AI 자막" || s == "AI captions" || s == "AI Captions" || s == "AI 字幕" ? L("AI 자막") : s
    }
}

/// Localised string (key = the Korean source text).
func L(_ s: String) -> String {
    let lang = AppLanguage.current
    guard lang != .ko else { return s }
    if let t = AppLanguage.table(lang)[s] { return t }
    // 3.0.1-zh: keys that stay English in en.json (e.g. InputKind.labelKey "Video Cue") fall back to zh-hardcoded.json
    if lang == .zh, let t = AppLanguage.chineseHardcoded[s] { return t }
    return LocalizedTemplates.match(s, lang: lang) ?? s
}

/// Hard-coded English UI text (terms/buttons that are English in every language, e.g. "CUT", "AUTO",
/// "Quick Play"). Korean and English keep the original English term; Chinese comes from
/// Resources/zh-hardcoded.json (key = the exact English literal).
func LH(_ s: String) -> String {
    guard AppLanguage.current == .zh else { return s }
    return AppLanguage.chineseHardcoded[s] ?? s
}

/// Status text formatted in C ("연결 실패: Connection refused") has no exact key: match it against the
/// "%@" templates in en.json / zh.json and fill the localised template with the same parts. Results are cached.
private enum LocalizedTemplates {
    private static let lock = NSLock()
    private static var cache: [AppLanguage: [String: String?]] = [:]
    private static var compiled: [AppLanguage: [(NSRegularExpression, String)]] = [:]

    private static func templates(_ lang: AppLanguage) -> [(NSRegularExpression, String)] {
        if let t = compiled[lang] { return t }
        let t: [(NSRegularExpression, String)] = AppLanguage.table(lang).compactMap { k, v in
            guard k.contains("%@"), !k.hasPrefix("%@") || k.count > 2 else { return nil }
            let parts = k.components(separatedBy: "%@").map { NSRegularExpression.escapedPattern(for: $0) }
            guard let re = try? NSRegularExpression(pattern: "^" + parts.joined(separator: "(.*?)") + "$",
                                                    options: [.dotMatchesLineSeparators]) else { return nil }
            return (re, v)
        }.sorted { $0.0.pattern.count > $1.0.pattern.count }   // most specific template first
        compiled[lang] = t
        return t
    }

    static func match(_ s: String, lang: AppLanguage) -> String? {
        lock.lock(); defer { lock.unlock() }
        var c = cache[lang] ?? [:]
        if let existing = c[s] { return existing }
        var out: String?
        let ns = s as NSString
        let table = AppLanguage.table(lang)
        for (re, localized) in templates(lang) {
            guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { continue }
            var args = (1..<m.numberOfRanges).map { ns.substring(with: m.range(at: $0)) }
            args = args.map { table[$0] ?? $0 }   // a translatable part (e.g. a nested status)
            var t = "", it = args.makeIterator(), rest = Substring(localized)
            while let r = rest.range(of: "%@") { t += rest[..<r.lowerBound] + (it.next() ?? ""); rest = rest[r.upperBound...] }
            out = t + rest
            break
        }
        if c.count > 2000 { c.removeAll() }
        c[s] = out
        cache[lang] = c
        return out
    }
}

/// Localised template with `%@` placeholders filled in order (`%%` = literal percent).
func Lf(_ template: String, _ args: String...) -> String {
    let t = L(template)
    var out = ""
    var it = args.makeIterator()
    var chars = Array(t)
    var i = 0
    while i < chars.count {
        if chars[i] == "%", i + 1 < chars.count {
            if chars[i + 1] == "@" { out += it.next() ?? ""; i += 2; continue }
            if chars[i + 1] == "%" { out += "%"; i += 2; continue }
        }
        out.append(chars[i]); i += 1
    }
    chars.removeAll()
    return out
}


extension Notification.Name { static let hongMixLanguageChanged = Notification.Name("HongMixLanguageChanged") }
