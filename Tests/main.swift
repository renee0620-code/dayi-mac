// 引擎測試：swiftc Sources/Engine.swift Tests/main.swift -o /tmp/dayi-test && /tmp/dayi-test
// 答案來源：Windows 大易 8.0 官方使用說明的例子（NM?→龜、U?P→鄭、=A→Ａ …）與公開字碼表本身。
import Foundation

var failed = 0
func check(_ ok: Bool, _ msg: String, line: Int = #line) {
    if ok { print("  ok  \(msg)") } else { print("  FAIL(line \(line)) \(msg)"); failed += 1 }
}

let cinPath = ProcessInfo.processInfo.environment["DAYI_CIN"] ?? "Resources/dayi3.cin"
let table = DayiTable(cin: try! String(contentsOfFile: cinPath, encoding: .utf8))
func newEngine() -> Engine { Engine(table: table) }

/// 把一串 "NMR" 之類的碼一個個送進去，最後回傳最後一次的輸出
@discardableResult
func type(_ e: Engine, _ s: String) -> Output {
    var o = Output()
    for ch in s {
        let up = String(ch)
        let isUpper = ch.isUppercase
        _ = isUpper
        o = e.handle(.char(Character(up.lowercased()), shift: false))
    }
    return o
}

print("字碼表")
check(table.entries.count > 18000, "載入 \(table.entries.count) 筆")
check(table.rootName.count == 42, "40 個字根鍵＋符、標兩個（\(table.rootName.count)）")
check(table.lookup("A").first == "人", "A → 人 \(table.lookup("A"))")

print("單字：空白結束")
do {
    let e = newEngine()
    // 找一個只有一個字的三碼來測直接上字
    let code = table.entries.first { $0.code.count == 3 && table.lookup($0.code).count == 1 }!
    let o = type(e, code.code) ; check(o.commit.isEmpty && o.composing.count == 3, "打完碼還沒上字，組字區 \(o.composing)")
    let o2 = e.handle(.space); check(o2.commit == code.text && o2.consumed, "空白 → \(code.code) 上 \(code.text)")
    check(!e.hasComposition, "上字後組字區清空")
}

print("重複字：候選窗")
do {
    let e = newEngine()
    type(e, "NMR")
    let o = e.handle(.space)
    check(o.candidates.contains("龜") && o.candidates.count >= 2, "NMR + 空白 列出候選 \(o.candidates)")
    let i = o.candidates.firstIndex(of: "龜")!
    // 用選字鍵或 Shift+數字選到「龜」
    let key: Key = i == 0 ? .space : (i <= 5 ? .char(Engine.selKeys[i - 1], shift: false) : .char(Character(String(i)), shift: true))
    let r = e.handle(key)
    check(r.commit == "龜", "第 \(i) 個選字鍵 → 龜")
}
do {
    let e = newEngine(); type(e, "NMR"); let o = e.handle(.space)
    let r = e.handle(.space); check(r.commit == o.candidates[0], "空白＝第 0 個 \(r.commit)")
}
do {
    // 選字鍵 1~5、Shift+6~9
    let code = table.entries.first { table.lookup($0.code).count >= 9 && $0.code.count <= 3 }!.code
    for i in 1...9 {
        let e = newEngine(); type(e, code); _ = e.handle(.space)
        let k: Key = i <= 5 ? .char(Engine.selKeys[i - 1], shift: false) : .char(Character(String(i)), shift: true)
        let r = e.handle(k)
        check(r.commit == table.lookup(code)[i], "\(code) 的第 \(i) 個 = \(r.commit)")
    }
    let e = newEngine(); type(e, code); _ = e.handle(.space)
    let r = e.handle(.char("6", shift: false))   // 沒按 Shift 的 6 是字根「門」，不是選字
    check(r.commit == table.lookup(code)[0] && r.composing == "門", "候選中直接打字根 → 先上第 0 個，並開始新字 \(r.commit)/\(r.composing)")
}

print("萬用碼（手冊範例）")
do {
    let e = newEngine(); type(e, "nm"); _ = e.handle(.char("/", shift: true))
    let o = e.handle(.space); check(o.candidates.contains("龜") || o.pageCount > 1, "NM? 找得到龜")
    check(table.lookup("NM?").contains("龜"), "lookup NM? 含 龜")
    check(table.lookup("U?P").contains("鄭"), "lookup U?P 含 鄭")
    check(table.lookup("U*P").contains("鄭"), "lookup U*P 含 鄭")
    let e2 = newEngine(); let o2 = e2.handle(.char("/", shift: true)); check(!o2.consumed, "沒有碼時 ? 直接放行")
}

print("翻頁")
do {
    let e = newEngine(); type(e, "a"); _ = e.handle(.char("/", shift: true))
    let o = e.handle(.space)
    check(o.pageCount > 1 && o.candidates.count == 10, "A? 有 \(o.pageCount) 頁")
    let n = e.handle(.pageNext); check(n.page == 1 && n.candidates != o.candidates, "下一頁")
    let p = e.handle(.pagePrev); check(p.page == 0 && p.candidates == o.candidates, "上一頁")
    let r = e.handle(.char("'", shift: false)); check(r.commit == o.candidates[1], "翻回第一頁後選第 1 個")
}

print("符號與全形（= 加一個鍵）")
do {
    let e = newEngine(); _ = e.handle(.char("=", shift: false))
    let o = e.handle(.space)
    check(o.candidates.first == "。" && o.candidates.contains("，"), "= + 空白 → 標點 \(o.candidates)")
    let e2 = newEngine(); _ = e2.handle(.char("=", shift: false)); _ = e2.handle(.char("a", shift: false))
    let o2 = e2.handle(.space); check(o2.candidates.first == "Ａ", "=A → Ａ \(o2.candidates)")
    let e3 = newEngine(); _ = e3.handle(.char("=", shift: false)); _ = e3.handle(.char("1", shift: false))
    check(e3.handle(.space).candidates.prefix(3) == ["１", "①", "⑴"], "=1 → １ ① ⑴")
    let e4 = newEngine(); _ = e4.handle(.char("=", shift: false)); _ = e4.handle(.char("4", shift: true))   // = $
    check(e4.handle(.space).candidates.first == "＄", "=$ → ＄")
    let e5 = newEngine(); _ = e5.handle(.char("=", shift: false)); _ = e5.handle(.char("1", shift: true))   // = !
    check(e5.handle(.space).candidates.contains("あ"), "=! 含平假名")
}

print("編輯鍵")
do {
    let e = newEngine(); type(e, "ab")
    let b = e.handle(.backspace); check(b.consumed && b.composing.count == 1, "退格刪一碼")
    let x = e.handle(.escape); check(x.consumed && x.composing.isEmpty && !e.hasComposition, "Esc 清空")
    check(!e.handle(.backspace).consumed, "沒有組字時退格放行")
    check(!e.handle(.space).consumed, "沒有組字時空白放行")
    check(!e.handle(.enter).consumed, "沒有組字時 Enter 放行")
    check(!e.handle(.char("a", shift: true)).consumed, "沒有組字時 Shift+A（大寫）放行")
    check(!e.handle(.char("-", shift: false)).consumed, "沒有組字時 - 放行")
    type(e, "ab"); let en = e.handle(.enter); check(en.commit == "ab", "Enter 直接上打的字母")
    // 超過 4 碼
    type(e, "abcde"); check(e.buf.count == 4, "最多 4 碼")
    // 錯誤碼
    e.reset(); type(e, "zzzz"); let bad = e.handle(.space); check(bad.beep && bad.commit.isEmpty && !e.hasComposition, "查無此碼：嗶＋自動清除")
    // 候選中退格回到組字
    e.reset(); type(e, "nmr"); _ = e.handle(.space); let bs = e.handle(.backspace)
    check(bs.candidates.isEmpty && bs.composing.count == 2, "候選中退格 → 回到修改碼")
    // 候選中其他鍵：先上第 0 個，鍵放行
    e.reset(); type(e, "nmr"); _ = e.handle(.space); let pass = e.handle(.char("a", shift: true))
    check(!pass.consumed && !pass.commit.isEmpty, "候選中按其他鍵：先上第 0 個再放行")
}

print("中英切換")
do {
    let e = newEngine(); type(e, "ab"); e.toggleMode()
    check(e.english && !e.hasComposition, "切英文丟掉組字")
    check(!e.handle(.char("a", shift: false)).consumed && !e.handle(.space).consumed, "英文模式全部放行")
    e.toggleMode(); check(!e.english && type(e, "a").consumed, "切回中文")
}

print("自建詞庫")
do {
    table.loadUser("# 註解\nAJ 月人\nzz\nAA 重複的碼 超過兩欄也行\nXYZWV 太長\n")
    check(table.lookup("AJ").contains("月人"), "自建詞 AJ → 月人，排在內建後面")
    check(!table.lookup("XYZWV").contains("太長"), "超過 4 碼的自建詞被忽略")
}

print(failed == 0 ? "\n全部通過" : "\n失敗 \(failed) 項")
exit(failed == 0 ? 0 : 1)
