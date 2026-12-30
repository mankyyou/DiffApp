#if DEBUG
import AppKit
import DiffCore

extension AppDelegate {
    func checkUI() {
        let view = workspace!
        func capture(_ name: String) {
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:rep)
            try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/\(name).png"))
        }
        func positions() {
            for pane in [view.left,view.right] {
                let manager = pane.editor.layoutManager!
                print(pane.isLeft ? "LEFT" : "RIGHT", pane.editor.frame, pane.editor.textContainerOrigin)
                for (i,row) in pane.editor.rows.enumerated() {
                    guard let index = pane.editor.index(row) else { continue }
                    let char = pane.doc.starts[index]
                    let rect = char == pane.editor.string.utf16.count ? manager.extraLineFragmentRect :
                        manager.lineFragmentRect(forGlyphAt:manager.glyphIndexForCharacter(at:char),effectiveRange:nil)
                    let y = rect.minY + pane.editor.textContainerOrigin.y
                    if abs(y-(topMargin + CGFloat(i)*lineHeight)) > 0.1 {
                        fatalError("MISALIGNED row \(i), line \(index), rect \(rect), y \(y)")
                    }
                }
            }
        }
        capture("empty")
        view.showExample()
        capture("example")
        positions()
        view.navigate(1)
        view.merge(leftward:true)
        precondition(view.result.added == 0)
        view.setBoth("first\nsecond\nthird\n", "start\nfirst\nadded\nsecond\nthird\nlast\n")
        capture("spacing")
        positions()
        view.setBoth("A\nB", "A\nC")
        window.makeFirstResponder(view.right.editor)
        view.merge(leftward:false)
        precondition(view.right.text == "A\nB")
        view.right.editor.undoManager?.undo()
        precondition(view.right.text == "A\nC", "Undo failed")
        view.right.editor.undoManager?.redo()
        precondition(view.right.text == "A\nB", "Redo failed")
        view.setBoth("","")
        view.left.editor.insertText("Xin chào\nViệt Nam",replacementRange:NSRange(location:0,length:0))
        view.refresh()
        positions()
        let large = (1...120).map(String.init).joined(separator:"\n")
        view.setBoth(large, "0\n" + large + "\n121")
        view.layoutSubtreeIfNeeded()
        view.left.scrollTo(555)
        precondition(abs(view.right.scrollY-555)<1)
        view.navigate(1)
        precondition(view.right.scrollY > 2000)
        positions()
        view.setBoth(String(repeating:"x",count:300),"short")
        view.layoutSubtreeIfNeeded()
        print("Long line width",view.left.editor.frame.width)
        precondition(view.left.editor.frame.width>2000)
        view.setBoth("","")
        view.showExample()
        view.appearance = NSAppearance(named:.darkAqua)
        capture("dark")
        print("Finished UI checks")
        exit(0)
    }
}
#endif
