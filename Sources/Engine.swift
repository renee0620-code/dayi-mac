// 大易輸入法引擎：純 Swift、不碰 AppKit，可以單獨測試。
// 操作規則仿照 Windows 大易 8.0 的使用說明：
//   - 打完碼按空白鍵結束；只有一個字就直接上字，有重複就列出候選
//   - 候選第 0 個＝空白鍵；第 1~5 個＝ ' [ ] - \ ；第 6~9 個＝Shift + 6 7 8 9
//   - 候選出現後「繼續打下一個碼」＝先上第 0 個字
//   - ? 或 * 是萬用碼；先按 = 再按一個鍵是全形符號
import Foundation

enum Key: Equatable {
    /// base 是鍵盤上該鍵「沒按 Shift」的美式字元（a-z 0-9 , . / ; ' [ ] - \ = `）
    case char(Character, shift: Bool)
    case space, backspace, escape, enter, pageNext, pagePrev
    case other
}

struct Output {
    var consumed = false          // true＝這個鍵輸入法吃掉了；false＝放行給應用程式
    var commit = ""               // 要上到文件的字
    var composing = ""            // 組字區顯示（字根字）
    var candidates: [String] = [] // 目前這一頁的候選字
    var page = 0
    var pageCount = 0
    var beep = false
}

// MARK: - 字碼表

final class DayiTable {
    private(set) var entries: [(code: String, text: String)] = []   // 照檔案順序，順序就是選字優先序
    private var byCode: [String: [String]] = [:]
    private(set) var rootName: [Character: Character] = [:]        // 鍵 → 字根字
    private var wildcardCache: [String: [String]] = [:]

    init(cin: String) {
        var section = ""
        for raw in cin.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") || line.isEmpty { continue }
            if line.hasPrefix("%keyname") { section = line.hasSuffix("begin") ? "key" : ""; continue }
            if line.hasPrefix("%chardef") { section = line.hasSuffix("begin") ? "char" : ""; continue }
            if line.hasPrefix("%") { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard parts.count >= 2 else { continue }
            if section == "key", let k = parts[0].uppercased().first, let n = parts[1].first {
                rootName[k] = n
            } else if section == "char" {
                add(code: parts[0].uppercased(), text: parts[1])
            }
        }
    }

    private func add(code: String, text: String) {
        if byCode[code]?.contains(text) ?? false { return }   // 表裡偶有重複列，不重複列出
        entries.append((code, text))
        byCode[code, default: []].append(text)
    }

    /// 自建詞庫：每行「碼 詞」，# 開頭是註解。排在內建字詞後面（Windows 版預設也是）。
    func loadUser(_ text: String) {
        var kept: [(code: String, text: String)] = []
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") || line.isEmpty { continue }
            let p = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard p.count >= 2 else { continue }
            let code = p[0].uppercased()
            guard code.count <= 4, code.allSatisfy({ isRoot($0) }) else { continue }
            kept.append((code, p[1]))
        }
        for (c, t) in kept where !(byCode[c]?.contains(t) ?? false) { add(code: c, text: t) }
        wildcardCache.removeAll()
    }

    func isRoot(_ c: Character) -> Bool { rootName[c] != nil }

    func lookup(_ code: String) -> [String] {
        if code.count == 2, code.first == "=" { return Symbols.generate(Array(code)[1]) + (byCode[code] ?? []) }
        if code.contains("?") || code.contains("*") { return wildcard(code) }
        return byCode[code] ?? []
    }

    /// 萬用碼：? 或 * 代表「一個以上的任意鍵」。
    /// 手冊的例子 U?P → 鄭（表中是 U7QP，中間兩碼），所以不能只代表單一鍵。
    private func wildcard(_ pattern: String) -> [String] {
        if let hit = wildcardCache[pattern] { return hit }
        let regex = "^" + pattern.map { ($0 == "?" || $0 == "*") ? ".+" : NSRegularExpression.escapedPattern(for: String($0)) }.joined() + "$"
        guard let re = try? NSRegularExpression(pattern: regex) else { return [] }
        var seen = Set<String>(), out: [String] = []
        for e in entries {
            let r = NSRange(e.code.startIndex..., in: e.code)
            if re.firstMatch(in: e.code, range: r) != nil, seen.insert(e.text).inserted { out.append(e.text) }
        }
        wildcardCache[pattern] = out
        return out
    }
}

// MARK: - 全形符號（= 加一個鍵）

enum Symbols {
    private static func range(_ a: UInt32, _ b: UInt32) -> [String] { (a...b).compactMap { Unicode.Scalar($0).map { String($0) } } }

    // 對照手冊「豐富多樣的全形符號輸入」那張表，每個鍵一組
    private static let families: [Character: String] = [
        "`": "☯☰☱☲☳☴☵☶☷",
        "~": "～∞∑√∫∮∝∠⊥∥∵∴≒≡≠≦≧",
        "%": "％‰½⅓⅔¼¾℃℉㎏㎝㎜㎡",
        "-": "＋－×÷＝≠±≒≦≧＜＞",
        "@": range(0x391, 0x3A9).joined() + range(0x3B1, 0x3C9).joined(),
        "#": "△▲▽▼◢◣◥◤▷◁",
        "$": "＄￥€￡￠¢£¥₩",
        "^": "♂♀☒✈☎☏✉☑✔✘",
        "&": "卍☼☽☄☀☁☂☃",
        "*": "★☆◇◆□■○●◎※",
        ")": "◎㊣©®™☯",
        "/": "♈♉♊♋♌♍♎♏♐♑♒♓",
        "\\": "←↑→↓↖↗↘↙↔↕➸➔",
        "[": "【】｛｝〔〕〈〉《》〖〗",
        "{": "「」『』〝〞‘’“”",
        "]": "︵︶︷︸︻︼︹︺︿﹀",
        "}": "✝♩♪♫♬♭♮♯",
        "|": "▌▋▊▉█▏▎▍",
    ]

    static func generate(_ c: Character) -> [String] {
        var out: [String] = []
        let u = c.unicodeScalars.first!.value
        if c.isLetter, let a = c.asciiValue {
            let i = UInt32(a) - (c.isUppercase ? 65 : 97)
            out += [fw(65 + i), fw(97 + i), sc(0x249C + i), sc(0x24D0 + i)]
        } else if c.isNumber, let a = c.asciiValue {
            let n = a == 48 ? 10 : UInt32(a) - 48     // 0 當 10
            out += [c == "0" ? "０" : fw(UInt32(a)), sc(0x2460 + n - 1), sc(0x2474 + n - 1), sc(0x3220 + n - 1), sc(0x2776 + n - 1)]
        } else if u >= 0x21 && u <= 0x7E {
            out.append(fw(u))
        }
        if c == "!" { out += range(0x3041, 0x3093) }        // 平假名
        if c == "(" { out += range(0x30A1, 0x30F6) }        // 片假名
        if let f = families[c] { out += f.map(String.init) }
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }
    }
    private static func fw(_ u: UInt32) -> String { sc(u + 0xFEE0) }
    private static func sc(_ u: UInt32) -> String { Unicode.Scalar(u).map { String($0) } ?? "" }
}

// MARK: - 引擎

final class Engine {
    static let pageSize = 10
    static let maxCodes = 4
    /// 候選第 1~5 個的選字鍵（候選第 0 個是空白鍵）
    static let selKeys: [Character] = ["'", "[", "]", "-", "\\"]
    private static let shifted: [Character: Character] = [
        "1": "!", "2": "@", "3": "#", "4": "$", "5": "%", "6": "^", "7": "&", "8": "*", "9": "(", "0": ")",
        "-": "_", "=": "+", "[": "{", "]": "}", "\\": "|", ";": ":", "'": "\"", ",": "<", ".": ">", "/": "?", "`": "~",
    ]

    let table: DayiTable
    var english = false
    private(set) var buf = ""
    private(set) var listing = false
    private var cands: [String] = []
    private var page = 0

    init(table: DayiTable) { self.table = table }

    var hasComposition: Bool { !buf.isEmpty }

    func reset() { buf = ""; listing = false; cands = []; page = 0 }

    /// 中英切換；組字中的碼直接丟掉
    func toggleMode() { english.toggle(); reset() }

    func handle(_ key: Key) -> Output {
        if english { return Output() }
        return listing ? handleListing(key) : handleTyping(key)
    }

    // 沒有候選窗的時候
    private func handleTyping(_ key: Key) -> Output {
        let idle = buf.isEmpty
        switch key {
        case .char(let c, let shift):
            let typed = typedChar(c, shift)
            if buf == "=" { buf.append(Character(typed.uppercased())); return state() }      // = 後面的符號鍵
            if (typed == "?" || typed == "*") && !idle && !buf.hasPrefix("=") {
                return buf.count >= Engine.maxCodes ? state(beep: true) : append(typed)
            }
            let up = Character(c.uppercased())
            if !shift && table.isRoot(up) {
                return buf.count >= Engine.maxCodes ? state(beep: true) : append(up)
            }
            return idle ? Output() : state(beep: true)                                         // 組字中按到不能用的鍵：忽略
        case .space:
            if idle { return Output() }
            let found = table.lookup(buf)
            if found.isEmpty { reset(); return Output(consumed: true, beep: true) }            // 組字錯誤：自動清除
            if found.count == 1 { let t = found[0]; reset(); return Output(consumed: true, commit: t) }
            cands = found; page = 0; listing = true
            return state()
        case .backspace:
            if idle { return Output() }
            buf.removeLast(); return state()
        case .escape:
            if idle { return Output() }
            reset(); return state()
        case .enter:
            if idle { return Output() }
            let raw = buf.lowercased(); reset()
            return Output(consumed: true, commit: raw)                                         // 直接上打的英文字母
        case .pageNext, .pagePrev, .other:
            return idle ? Output() : state()
        }
    }

    // 候選窗開著的時候
    private func handleListing(_ key: Key) -> Output {
        let pageItems = cands.count - page * Engine.pageSize
        func pick(_ i: Int) -> Output {
            guard i < min(Engine.pageSize, pageItems) else { return state(beep: true) }
            let t = cands[page * Engine.pageSize + i]; reset()
            return Output(consumed: true, commit: t)
        }
        switch key {
        case .space, .enter: return pick(0)
        case .escape: reset(); return state()
        case .backspace: listing = false; cands = []; page = 0; if !buf.isEmpty { buf.removeLast() }; return state()
        case .pageNext:
            if (page + 1) * Engine.pageSize < cands.count { page += 1 } else { page = 0 }
            return state()
        case .pagePrev:
            page = page > 0 ? page - 1 : (cands.count - 1) / Engine.pageSize
            return state()
        case .char(let c, let shift):
            if !shift, let i = Engine.selKeys.firstIndex(of: c) { return pick(i + 1) }
            if shift, let d = c.wholeNumberValue, (6...9).contains(d) { return pick(d) }
            let up = Character(c.uppercased())
            if !shift && table.isRoot(up) {                       // 繼續打下一個字：先上第 0 個
                var o = pick(0)
                buf = String(up)
                o.composing = composingText(); o.candidates = []; o.pageCount = 0
                return o
            }
            var o = pick(0); o.consumed = false                    // 其他鍵：先上第 0 個，鍵本身放行
            return o
        case .other: return state()
        }
    }

    private func append(_ c: Character) -> Output { buf.append(c); return state() }

    private func typedChar(_ c: Character, _ shift: Bool) -> Character {
        shift ? (Engine.shifted[c] ?? Character(c.uppercased())) : c
    }

    private func composingText() -> String {
        var out = ""
        for (i, c) in buf.enumerated() {
            if i == 1 && buf.first == "=" { out.append(c) } else { out.append(table.rootName[c].map { $0 } ?? c) }
        }
        return out
    }

    private func state(beep: Bool = false) -> Output {
        var o = Output(consumed: true, composing: composingText(), beep: beep)
        if listing {
            let s = page * Engine.pageSize
            o.candidates = Array(cands[s..<min(s + Engine.pageSize, cands.count)])
            o.page = page
            o.pageCount = (cands.count + Engine.pageSize - 1) / Engine.pageSize
        }
        return o
    }
}
