// 產生選單列小圖示 Resources/icon.tiff（一個「易」字）。用法：swift scripts/make-icon.swift
import Cocoa
let s: CGFloat = 32
let img = NSImage(size: NSSize(width: s, height: s))
img.lockFocus()
let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 26, weight: .medium), .foregroundColor: NSColor.black]
let str = NSAttributedString(string: "易", attributes: a)
let sz = str.size()
str.draw(at: NSPoint(x: (s - sz.width) / 2, y: (s - sz.height) / 2))
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.tiffRepresentation!.write(to: URL(fileURLWithPath: "Resources/icon.tiff"))
