// macOS 輸入法外殼（InputMethodKit）：把按鍵翻成引擎的 Key，把引擎的輸出畫到畫面上。
import Cocoa
import InputMethodKit

// 實體鍵位（美式鍵盤 keyCode）→ 沒按 Shift 的字元。用實體鍵位而不是輸入的字元，
// 這樣不管系統鍵盤配置是什麼，大易的字根位置都不會跑掉。
private let baseChar: [UInt16: Character] = [
    0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v", 11: "b", 12: "q", 13: "w",
    14: "e", 15: "r", 16: "y", 17: "t", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
    26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "o", 32: "u", 33: "[", 34: "i", 35: "p", 37: "l", 38: "j",
    39: "'", 40: "k", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "n", 46: "m", 47: ".", 50: "`",
]

enum Shared {
    static var table = DayiTable(cin: "")
    static var english = false
    static let panel = CandidatePanel()
    static var userDictURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DaYi/myDayi.txt")
    }

    static func load() {
        if let u = Bundle.main.url(forResource: "dayi3", withExtension: "cin"),
           let s = try? String(contentsOf: u, encoding: .utf8) {
            table = DayiTable(cin: s)
        }
        let f = userDictURL
        if !FileManager.default.fileExists(atPath: f.path) {
            try? FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? "# 自建詞庫：每行「大易碼 詞」，碼最多 4 碼（用鍵盤上的字母或符號，例如 AJ 代表「人月」的碼）。\n# 例：\n# A,E 示範詞\n".write(to: f, atomically: true, encoding: .utf8)
        }
        if let s = try? String(contentsOf: f, encoding: .utf8) { table.loadUser(s) }
    }
}

@objc(DaYiInputController)
final class DaYiInputController: IMKInputController {
    private var engine: Engine
    private var shiftAlone = false      // 單按 Shift（中間沒按別的鍵）才切換中英
    private var marked = false          // 我們目前是否在文件裡放了組字

    override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        engine = Engine(table: Shared.table)
        engine.english = Shared.english
        super.init(server: server, delegate: delegate, client: inputClient)
    }

    override func recognizedEvents(_ sender: Any!) -> Int {
        // 收滑鼠按下：按住 Shift 點滑鼠（例如延伸選取）不能被當成「單按 Shift」而切到英文
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]).rawValue)
    }

    override func activateServer(_ sender: Any!) {
        // 每次切進大易（換輸入法或換 App）一律從中文開始：英文模式只是暫時的，
        // 否則某次誤觸 Shift 之後，切回大易永遠打出英文、看起來像切不過去
        Shared.english = false
        engine = Engine(table: Shared.table)
        engine.english = false
        clear(sender)
    }

    override func deactivateServer(_ sender: Any!) { clear(sender) }
    override func commitComposition(_ sender: Any!) { clear(sender) }

    private func clear(_ sender: Any!) {
        engine.reset()
        Shared.panel.hide()
        if marked {
            (sender as? IMKTextInput)?.setMarkedText("", selectionRange: NSRange(location: 0, length: 0),
                                                     replacementRange: NSRange(location: NSNotFound, length: 0))
            marked = false
        }
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event = event, let client = sender as? IMKTextInput else { return false }
        switch event.type {
        case .flagsChanged:
            handleFlags(event, client)
            return false
        case .keyDown:
            shiftAlone = false
            return handleKey(event, client)
        default:
            shiftAlone = false      // 滑鼠按下
            return false
        }
    }

    // 左右 Shift 單按放開 → 切換中英
    private func handleFlags(_ e: NSEvent, _ client: IMKTextInput) {
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard e.keyCode == 56 || e.keyCode == 60 else { shiftAlone = false; return }
        if flags.contains(.shift) {
            shiftAlone = flags == .shift
        } else if shiftAlone {
            shiftAlone = false
            toggle(client)
        }
    }

    private func toggle(_ client: IMKTextInput) {
        engine.toggleMode()
        Shared.english = engine.english
        clear(client)
        Shared.panel.flash(engine.english ? "英" : "中", near: client)
    }

    private func handleKey(_ e: NSEvent, _ client: IMKTextInput) -> Bool {
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if !flags.isDisjoint(with: [.command, .control, .option]) {
            if engine.hasComposition { clear(client) }       // 組字中按快速鍵：丟掉組字，快速鍵放行
            return false
        }
        let key: Key
        switch e.keyCode {
        case 49: key = .space
        case 51: key = .backspace
        case 53: key = .escape
        case 36, 76: key = .enter
        case 124, 125, 121: key = .pageNext     // → ↓ PageDown
        case 123, 126, 116: key = .pagePrev     // ← ↑ PageUp
        default:
            if e.modifierFlags.contains(.numericPad) { key = .other }   // 小鍵盤：直接輸入半形數字
            else if let c = baseChar[e.keyCode] { key = .char(c, shift: flags.contains(.shift)) }
            else { key = .other }
        }
        let out = engine.handle(key)
        apply(out, client)
        return out.consumed
    }

    private func apply(_ out: Output, _ client: IMKTextInput) {
        let none = NSRange(location: NSNotFound, length: 0)
        if !out.commit.isEmpty { client.insertText(out.commit, replacementRange: none); marked = false }
        if out.composing.isEmpty {
            // 只清掉「我們自己設的」組字；放行的按鍵絕不碰文件（否則選取的字會被換成空字串）
            if marked { client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: none); marked = false }
        } else {
            let s = NSAttributedString(string: out.composing, attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue])
            client.setMarkedText(s, selectionRange: NSRange(location: (out.composing as NSString).length, length: 0), replacementRange: none)
            marked = true
        }
        if out.candidates.isEmpty { Shared.panel.hide() }
        else { Shared.panel.show(out.candidates, page: out.page, pageCount: out.pageCount, near: client) }
        if out.beep { NSSound.beep() }
    }

    // 輸入法選單（選單列圖示）
    override func menu() -> NSMenu! {
        let m = NSMenu()
        for (title, sel) in [("中文／英數（單按 Shift）", #selector(menuToggle)),
                             ("重新載入自建詞庫", #selector(menuReload)),
                             ("開啟自建詞庫檔案", #selector(menuOpenUser))] {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: ""); i.target = self; m.addItem(i)
        }
        return m
    }
    @objc private func menuToggle() { if let c = client() { toggle(c) } }
    @objc private func menuReload() { Shared.load(); engine = Engine(table: Shared.table); engine.english = Shared.english }
    @objc private func menuOpenUser() { NSWorkspace.shared.open(Shared.userDictURL) }
}

// MARK: - 候選窗（跟著游標，橫列，最多 10 個）

final class CandidatePanel {
    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private var hideTimer: Timer?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        let box = NSView()
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        box.layer?.cornerRadius = 6
        box.layer?.borderWidth = 0.5
        box.layer?.borderColor = NSColor.separatorColor.cgColor
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -8),
            label.topAnchor.constraint(equalTo: box.topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -4),
        ])
        panel.contentView = box
    }

    func show(_ items: [String], page: Int, pageCount: Int, near client: IMKTextInput) {
        hideTimer?.invalidate()
        let text = NSMutableAttributedString()
        let num: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]
        let cand: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.labelColor]
        for (i, s) in items.enumerated() {
            text.append(NSAttributedString(string: "\(i)", attributes: num))
            text.append(NSAttributedString(string: s + (i < items.count - 1 ? "  " : ""), attributes: cand))
        }
        if pageCount > 1 { text.append(NSAttributedString(string: "   \(page + 1)/\(pageCount)", attributes: num)) }
        place(text, near: client)
    }

    func flash(_ s: String, near client: IMKTextInput) {
        place(NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 22), .foregroundColor: NSColor.labelColor]), near: client)
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: false) { [weak self] _ in self?.hide() }
    }

    func hide() { hideTimer?.invalidate(); panel.orderOut(nil) }

    private func place(_ text: NSAttributedString, near client: IMKTextInput) {
        label.attributedStringValue = text
        let size = label.fittingSize
        let w = size.width + 16, h = size.height + 8
        var r = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &r)
        var origin = NSPoint(x: r.minX, y: r.minY - h - 2)
        if let scr = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: r.minX, y: r.minY)) }) ?? NSScreen.main {
            let v = scr.visibleFrame
            if origin.y < v.minY { origin.y = r.maxY + 2 }
            origin.x = min(max(origin.x, v.minX), v.maxX - w)
        }
        panel.setFrame(NSRect(x: origin.x, y: origin.y, width: w, height: h), display: true)
        panel.orderFrontRegardless()
    }
}
