import AppKit
import DiffCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow!
    var workspace: Workspace!
    func applicationDidFinishLaunching(_ notification: Notification) {
        let size = NSRect(x:0,y:0,width:1130,height:710)
        window = NSWindow(contentRect:size,styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],
                          backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.title = "DiffNote"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width:840,height:470)
        window.backgroundColor = .canvas
        window.delegate = self
        workspace = Workspace(frame:size)
        window.contentView = workspace
        setupMenu()
        window.center()
        #if DEBUG
        if CommandLine.arguments.contains("--check-ui") {
            DispatchQueue.main.async { self.checkUI() }
            return
        }
        #endif
        window.setFrameAutosaveName("DiffNoteWorkspace")
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(workspace.left.editor)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        guard workspace.canDiscard() else { return false }
        workspace.left.savedText = workspace.left.text
        workspace.right.savedText = workspace.right.text
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        workspace?.canDiscard() == false ? .terminateCancel : .terminateNow
    }

    @objc func nextChange() { workspace.navigate(1) }
    @objc func prevChange() { workspace.navigate(-1) }
    @objc func mergeLeft() { workspace.merge(leftward:true) }
    @objc func mergeRight() { workspace.merge(leftward:false) }
    @objc func undo() { workspace.focused.editor.undoManager?.undo() }
    @objc func redo() { workspace.focused.editor.undoManager?.redo() }
    private func setupMenu() {
        let menu = NSMenu()
        func section(_ title:String) -> NSMenu {
            let group = NSMenu(title:title)
            menu.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu = group
            return group
        }
        func item(_ menu:NSMenu, _ title:String, _ key:String, _ action:Selector, _ target:AnyObject? = nil,
                  _ flags:NSEvent.ModifierFlags = .command) {
            let actionItem = menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            actionItem.keyEquivalentModifierMask = flags
            actionItem.target = target
        }
        let app = section("DiffNote")
        item(app,"Giới thiệu DiffNote","",#selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        app.addItem(.separator())
        item(app,"Ẩn DiffNote","h",#selector(NSApplication.hide(_:)))
        item(app,"Thoát DiffNote","q",#selector(NSApplication.terminate(_:)))
        let file = section("Tệp")
        item(file,"Mở tệp…","o",#selector(Workspace.openFocused),workspace)
        item(file,"Lưu thành…","s",#selector(Workspace.saveFocused),workspace)
        item(file,"Xóa cả hai","n",#selector(Workspace.clear),workspace)
        file.addItem(.separator())
        item(file,"Đóng","w",#selector(NSWindow.performClose(_:)))
        let edit = section("Sửa")
        item(edit,"Hoàn tác","z",#selector(undo),self)
        item(edit,"Làm lại","z",#selector(redo),self,[.command,.shift])
        edit.addItem(.separator())
        item(edit,"Cắt","x",#selector(NSText.cut(_:)))
        item(edit,"Sao chép","c",#selector(NSText.copy(_:)))
        item(edit,"Dán","v",#selector(NSText.paste(_:)))
        item(edit,"Chọn tất cả","a",#selector(NSText.selectAll(_:)))
        item(edit,"Tìm…","f",#selector(NSTextView.performFindPanelAction(_:)))
        edit.items.last?.tag = NSTextFinder.Action.showFindInterface.rawValue
        let diff = section("So sánh")
        item(diff,"So sánh","\r",#selector(Workspace.explicitCompare),workspace)
        item(diff,"Vùng tiếp theo","]",#selector(nextChange),self)
        item(diff,"Vùng trước","[",#selector(prevChange),self)
        item(diff,"Chép sang trái",String(UnicodeScalar(NSLeftArrowFunctionKey)!),#selector(mergeLeft),self,[.command,.option])
        item(diff,"Chép sang phải",String(UnicodeScalar(NSRightArrowFunctionKey)!),#selector(mergeRight),self,[.command,.option])
        diff.addItem(.separator())
        item(diff,"Đổi bên","d",#selector(Workspace.swapSides),workspace,[.command,.shift])
        item(diff,"Văn bản mẫu","",#selector(Workspace.showExample),workspace)
        let win = section("Cửa sổ")
        item(win,"Thu nhỏ","m",#selector(NSWindow.performMiniaturize(_:)))
        item(win,"Thu phóng","",#selector(NSWindow.performZoom(_:)))
        NSApp.windowsMenu = win
        NSApp.mainMenu = menu
    }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
