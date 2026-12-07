// 真機測試用宿主：開一個文字視窗，切到大易，自己送按鍵，把視窗裡的字寫進檔案。
// 用法：DAYI_KEYS="n m r SPACE" HOST_OUT=/tmp/out.txt /tmp/dayi-host
// 按鍵語法：單一字元（a-z 0-9 , . / ; ' [ ] - \ = `）、+字元（加 Shift）、SPACE BS ESC ENTER RIGHT LEFT、TAPSHIFT、WAIT
import Cocoa
import Carbon

let modeID = "com.dayimac.inputmethod.DaYi"
let codes: [String: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
    "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25,
    "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38,
    "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "`": 50,
    "SPACE": 49, "BS": 51, "ESC": 53, "ENTER": 36, "RIGHT": 124, "LEFT": 123,
]
let env = ProcessInfo.processInfo.environment
let outPath = env["HOST_OUT"] ?? "/tmp/dayi-host-out.txt"
var log = ""

func src(_ id: String) -> TISInputSource? {
    (TISCreateInputSourceList(["TISPropertyInputSourceID": id] as CFDictionary, true)?.takeRetainedValue() as? [TISInputSource])?.first
}
func post(_ code: CGKeyCode, shift: Bool = false, down: Bool) {
    let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
    e.flags = (shift && code != 56) ? .maskShift : (code == 56 && down ? .maskShift : [])
    e.post(tap: .cghidEventTap)
}
func tap(_ code: CGKeyCode, shift: Bool = false) {
    post(code, shift: shift, down: true); usleep(30_000); post(code, shift: shift, down: false); usleep(120_000)
}

final class Del: NSObject, NSApplicationDelegate {
    var win: NSWindow!
    var tv: NSTextView!
    func applicationDidFinishLaunching(_ n: Notification) {
        tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
        tv.font = .systemFont(ofSize: 18)
        win = NSWindow(contentRect: NSRect(x: 200, y: 400, width: 600, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        win.contentView = tv
        win.title = "DaYi test host"
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(tv)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.run() }
    }
    func run() {
        let prev = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        guard let mode = src(modeID) else { log += "NO SOURCE\n"; finish(); return }
        log += "enable mode \(TISEnableInputSource(mode))\n"
        let rc = TISSelectInputSource(mode)
        log += "select \(rc)\n"
        _ = prev
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            for _ in 0..<20 where !self.isFront() { NSApp.activate(ignoringOtherApps: true); self.win.makeKeyAndOrderFront(nil); RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
            guard self.isFront() else { log += "HOST NOT FRONT — 不送鍵（最前面是 \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?")，視窗是主視窗：\(self.win.isKeyWindow)）\n"; self.finish(); return }
            for tok in (env["DAYI_KEYS"] ?? "").split(separator: " ").map(String.init) {
                // 每個鍵之前都確認宿主還在最前面，被搶走就中止，絕不把鍵送進別人的視窗
                guard self.isFront() else { log += "中止：焦點被搶走（在 \(tok) 之前）\n"; break }
                if tok == "WAIT" { usleep(500_000) }
                else if tok == "TAPSHIFT" { post(56, down: true); usleep(60_000); post(56, down: false); usleep(200_000) }
                else if tok.hasPrefix("+"), let c = codes[String(tok.dropFirst())] { tap(c, shift: true) }
                else if let c = codes[tok] { tap(c) }
                else { log += "未知按鍵 \(tok)\n" }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            self.finish()
        }
    }
    // 安全條件：最前面的 App 必須是測試宿主自己（鍵盤事件只會送進最前面的 App）；主視窗不對就自己補設
    func isFront() -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() else { return false }
        if !win.isKeyWindow { win.makeKeyAndOrderFront(nil); win.makeFirstResponder(tv); RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        return true
    }
    func finish() {
        if let back = env["HOST_RESTORE"], let s = src(back) { log += "restore \(TISSelectInputSource(s))\n" }
        let cur = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        let id = TISGetInputSourceProperty(cur, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? "?"
        log += "current source: \(id)\n"
        try? (log + "TEXT<<" + tv.string + ">>\n").write(toFile: outPath, atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let d = Del()
app.delegate = d
app.run()
