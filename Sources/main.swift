import Cocoa
import InputMethodKit
import Carbon

// 命令列小工具（安裝腳本與測試用）：
//   DaYi --enable          註冊並啟用大易輸入來源
//   DaYi --select <id>     切換到某個輸入來源（例如測完切回原本的）
//   DaYi --current         印出目前的輸入來源 id
let modeID = "com.dayimac.inputmethod.DaYi.Hant"

func sources(_ filter: [CFString: Any]? = nil) -> [TISInputSource] {
    (TISCreateInputSourceList(filter as CFDictionary?, true)?.takeRetainedValue() as? [TISInputSource]) ?? []
}
func sid(_ s: TISInputSource) -> String {
    guard let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceID) else { return "" }
    return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
}

let args = CommandLine.arguments
if args.count >= 2 {
    switch args[1] {
    case "--enable":
        let url = Bundle.main.bundleURL as CFURL
        TISRegisterInputSource(url)
        let all = sources([kTISPropertyInputSourceID: modeID])
        guard let s = all.first else { print("找不到 \(modeID)，請登出再登入一次"); exit(1) }
        TISEnableInputSource(s)
        print("已啟用 \(modeID)")
        exit(0)
    case "--select":
        guard args.count >= 3, let s = sources([kTISPropertyInputSourceID: args[2]]).first else { print("找不到輸入來源"); exit(1) }
        exit(TISSelectInputSource(s) == noErr ? 0 : 1)
    case "--current":
        if let c = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() { print(sid(c)) }
        exit(0)
    default: break
    }
}

Shared.load()
let name = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String ?? "DaYi_1_Connection"
let server = IMKServer(name: name, bundleIdentifier: Bundle.main.bundleIdentifier)
_ = server
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.run()
