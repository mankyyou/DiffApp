import AppKit
import DiffCore

final class Workspace: FlippedView {
    let left = Pane(left:true), right = Pane(left:false)
    let logo = NSImageView()
    let title = label("DiffNote",18,.bold)
    let sample = ActionButton("doc.text.magnifyingglass","Ví dụ","Thử so sánh văn bản mẫu")
    let swap = ActionButton("arrow.left.arrow.right","Đổi bên","Hoán đổi hai văn bản")
    let reset = ActionButton("trash","","Xóa cả hai văn bản")
    let settings = ActionButton("slider.horizontal.3","Tùy chọn","Tùy chọn so sánh",.outline)
    let compare = ActionButton("rectangle.split.2x1","So sánh","So sánh và đến thay đổi đầu tiên (⌘↩)",.primary)
    let separator = Tile(), bar = Tile()
    let status = label("",13,.medium,.muted)
    let position = label("",13,.medium,.muted,.right)
    let prev = ActionButton("chevron.up","","Thay đổi trước (⇧F3)",.outline)
    let next = ActionButton("chevron.down","","Thay đổi tiếp theo (F3)",.outline)
    let toLeft = ActionButton("arrow.left.to.line","","Chép nhóm đang chọn sang bản gốc",.outline)
    let toRight = ActionButton("arrow.right.to.line","","Chép nhóm đang chọn sang bản mới",.outline)
    let link = ActionButton("link","","Cuộn đồng bộ",.soft)
    let counts = [label("",12,.semibold,.plus,.center), label("",12,.semibold,.minus,.center),
                  label("",12,.semibold,.delta,.center)]
    let pills = [Tile(), Tile(), Tile()]
    var focused: Pane!
    private var syncing = false
    private var linked = true
    var options = Options()
    var result = Comparison("","")
    var selected = 0
    var pending: DispatchWorkItem?
    private var revision = 0
    private let queue = DispatchQueue(label:"DiffNote.compare",qos:.userInitiated)
    var dirty: Bool { left.hasChanges || right.hasChanges }
    private var example = false
    private var comparingEmpty = false
    var busy = false

    override init(frame:NSRect) {
        super.init(frame:frame)
        focused = left
        bar.color = .paper
        separator.color = .edge
        logo.image = Bundle.main.image(forResource:"AppIcon") ?? NSApp.applicationIconImage
        #if DEBUG
        logo.image = NSImage(contentsOfFile:".build/AppIcon.icns") ?? logo.image
        #endif
        logo.imageScaling = .scaleProportionallyUpOrDown
        add(bar,logo,title,sample,swap,reset,settings,compare,separator,status,link,position,prev,next,toLeft,toRight,left,right)
        for (pill,field) in zip(pills,counts) {
            pill.color = field.textColor!.withAlphaComponent(0.1)
            pill.radius = 6
            pill.addSubview(field)
            addSubview(pill)
        }
        link.tint = .teal
        link.run = { [weak self] in self?.toggleLink() }
        settings.run = { [weak self] in self?.showOptions() }
        compare.run = { [weak self] in self?.explicitCompare() }
        swap.run = { [weak self] in self?.swapSides() }
        reset.run = { [weak self] in self?.clear() }
        sample.run = { [weak self] in self?.showExample() }
        prev.run = { [weak self] in self?.navigate(-1) }
        next.run = { [weak self] in self?.navigate(1) }
        toLeft.run = { [weak self] in self?.merge(leftward:true) }
        toRight.run = { [weak self] in self?.merge(leftward:false) }
        for pane in [left,right] {
            pane.changed = { [weak self] in
                self?.example = false
                self?.refresh(delay:true)
            }
            pane.editor.didFocus = { [weak self, weak pane] in self?.focused = pane }
            pane.editor.moveChange = { [weak self] in self?.navigate($0) }
            pane.selectionChanged = { [weak self, weak pane] line in
                guard let self, let pane, !self.busy, pane === self.focused,
                      let i = self.result.changes.firstIndex(where:{ (pane.isLeft ? $0.left : $0.right).contains(line) })
                else { return }
                self.selected = i
                self.updateSelection()
            }
            pane.scrolled = { [weak self, weak pane] in
                guard let self, let pane, !self.syncing, self.linked else { return }
                self.syncing = true
                (pane.isLeft ? self.right : self.left).scrollTo(pane.scrollY)
                self.syncing = false
            }
            pane.open.run = { [weak self, weak pane] in if let pane { self?.pickFile(pane) } }
            pane.editor.openFile = { [weak self,weak pane] url in if let pane { self?.load(url,into:pane) } }
            pane.save.run = { [weak self, weak pane] in if let pane { self?.saveFile(pane) } }
            pane.paste.run = { [weak self, weak pane] in
                guard let self, let pane, let str = NSPasteboard.general.string(forType:.string), !str.isEmpty
                else { NSSound.beep(); return }
                self.window?.makeFirstResponder(pane.editor)
                pane.replace(str,undoable:true)
                pane.name = nil
                self.example = false
                self.refresh()
            }
            pane.copyAll.run = { [weak pane] in
                guard let pane else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(pane.text,forType:.string)
                pane.copyAll.glyph = "checkmark"
                pane.copyAll.needsDisplay = true
                DispatchQueue.main.asyncAfter(deadline:.now()+1) {
                    pane.copyAll.glyph = "doc.on.doc"
                    pane.copyAll.needsDisplay = true
                }
            }
        }
        render(result)
    }
    required init?(coder:NSCoder) { fatalError() }
    override func draw(_ dirtyRect:NSRect) { bounds.fill(.canvas) }
    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height
        bar.place(0,0,w,60)
        logo.place(92,12,36,36)
        title.place(133,18,120,25)
        sample.place(w-494,13,85,34)
        swap.place(w-405,13,99,34)
        reset.place(w-303,13,35,34)
        settings.place(w-250,13,110,34)
        compare.place(w-128,13,112,34)
        separator.place(0,59,w,1)
        let size = floor((w-44)/2)
        left.place(16,112,size,h-128)
        right.place(28+size,112,w-size-44,h-128)
        var x: CGFloat = 18
        for (pill,field) in zip(pills,counts) where !pill.isHidden {
            let width = ceil(field.intrinsicContentSize.width)+20
            pill.place(x,73,width,26)
            field.place(0,5,width,17)
            x += width+7
        }
        status.place(x,77,w-x-342,19)
        position.place(w-350,77,134,19)
        prev.place(w-204,71,32,30)
        next.place(w-168,71,32,30)
        toLeft.place(w-124,71,32,30)
        toRight.place(w-88,71,32,30)
        link.place(w-48,71,32,30)
    }

    func refresh(delay:Bool = false, jump:Bool = false) {
        revision += 1
        pending?.cancel()
        let token = revision
        let a = left.text, b = right.text, opts = options
        if !a.isEmpty && !b.isEmpty { comparingEmpty = true }
        if a.isEmpty && b.isEmpty { comparingEmpty = false }
        left.showHint(a.isEmpty && !comparingEmpty)
        right.showHint(b.isEmpty && !comparingEmpty)
        busy = true
        updateSelection()
        let job = DispatchWorkItem { [weak self] in
            guard let self, self.revision == token else { return }
            let finish: (Comparison) -> Void = { [weak self] value in
                guard let self, self.revision == token else { return }
                if self.left.editor.hasMarkedText() || self.right.editor.hasMarkedText() {
                    self.refresh(delay:true,jump:jump)
                    return
                }
                if jump { self.selected = 0 }
                self.render(value)
                if jump { self.reveal() }
            }
            if a.utf8.count + b.utf8.count < 12000 {
                finish(Comparison(a,b,options:opts))
            } else {
                self.status.stringValue = "Đang so sánh…"
                self.queue.async {
                    let value = Comparison(a,b,options:opts)
                    DispatchQueue.main.async { finish(value) }
                }
            }
        }
        pending = job
        if delay { DispatchQueue.main.asyncAfter(deadline:.now()+0.12,execute:job) }
        else { job.perform() }
    }

    func render(_ value:Comparison) {
        syncing = true
        result = value
        busy = false
        selected = min(selected,max(0,value.changes.count-1))
        left.display(value)
        right.display(value)
        let empty = left.text.isEmpty && right.text.isEmpty
        let ready = comparingEmpty && !empty
        if !ready {
            if left.text.isEmpty { left.editor.rows = [] }
            if right.text.isEmpty { right.editor.rows = [] }
            for pane in [left,right] {
                pane.editor.rows = pane.editor.rows.map { row in
                    Row(left:row.left,right:row.right,kind:.equal)
                }
            }
        }
        left.showHint(left.text.isEmpty && !ready)
        right.showHint(right.text.isEmpty && !ready)
        reset.isEnabled = !empty
        swap.isEnabled = !empty
        let visible = ready && !value.changes.isEmpty
        counts[0].stringValue = "＋ \(value.added) thêm"
        counts[1].stringValue = "− \(value.deleted) xóa"
        counts[2].stringValue = "∼ \(value.changed) sửa"
        for pill in pills { pill.isHidden = !visible }
        status.textColor = .muted
        if empty { status.stringValue = "Nhập hai văn bản để tự động so sánh" }
        else if !ready { status.stringValue = "Nhập văn bản còn lại hoặc nhấn So sánh với bên trống" }
        else if !visible {
            status.textColor = .teal
            status.stringValue = options == Options() ? "✓  Hai văn bản giống nhau" : "✓  Trùng khớp theo tùy chọn"
        } else { status.stringValue = "" }
        if linked { (focused === left ? right : left).scrollTo(focused.scrollY) }
        syncing = false
        updateSelection()
        needsLayout = true
    }
    private func updateSelection() {
        let active = comparingEmpty && !busy && result.changes.indices.contains(selected)
        [prev,next,toLeft,toRight].forEach { $0.isEnabled = active }
        if busy { return }
        position.stringValue = active ? "Vùng \(selected+1) / \(result.changes.count)" : ""
        for pane in [left,right] {
            pane.editor.selectedRows = active ? result.changes[selected].rows : nil
            pane.editor.needsDisplay = true
            pane.gutter.needsDisplay = true
        }
    }
    @objc func explicitCompare() {
        comparingEmpty = true
        refresh(jump:true)
    }
    func navigate(_ step:Int) {
        guard !busy, comparingEmpty, !result.changes.isEmpty else { return }
        selected = (selected+step+result.changes.count) % result.changes.count
        updateSelection()
        reveal()
    }
    private func reveal() {
        guard result.changes.indices.contains(selected) else { return }
        let y = CGFloat(result.changes[selected].rows.lowerBound)*lineHeight - lineHeight*3
        left.scrollTo(y)
        right.scrollTo(y)
    }
    func merge(leftward:Bool) {
        guard !busy, comparingEmpty, result.changes.indices.contains(selected) else { return }
        let target = leftward ? left : right
        let value = result.applying(selected,toLeft:leftward)
        let y = target.scrollY
        window?.makeFirstResponder(target.editor)
        target.replace(value,undoable:true)
        example = false
        refresh()
        target.scrollTo(y)
    }
    @objc func swapSides() {
        let a = left.text, b = right.text
        let name = left.name
        Swift.swap(&left.savedText,&right.savedText)
        left.name = right.name
        right.name = name
        left.replace(b,undoable:false)
        right.replace(a,undoable:false)
        refresh()
    }
    func canDiscard() -> Bool {
        if !dirty || example { return true }
        let alert = NSAlert()
        alert.messageText = "Bỏ nội dung đang soạn?"
        alert.informativeText = "Văn bản chưa lưu sẽ bị mất."
        alert.addButton(withTitle:"Hủy")
        alert.addButton(withTitle:"Bỏ nội dung")
        return alert.runModal() == .alertSecondButtonReturn
    }
    @objc func clear() {
        guard canDiscard() else { return }
        setBoth("","")
        window?.makeFirstResponder(left.editor)
    }
    func setBoth(_ a:String, _ b:String) {
        left.savedText = a
        right.savedText = b
        left.name = nil
        right.name = nil
        left.replace(a,undoable:false)
        right.replace(b,undoable:false)
        example = false
        comparingEmpty = false
        selected = 0
        left.scrollTo(0)
        right.scrollTo(0)
        refresh()
    }

    @objc func showExample() {
        guard canDiscard() else { return }
        setBoth("""
        # Kế hoạch ra mắt
        Dự án: Ứng dụng ghi chú
        Phiên bản: 1.2.0
        Ngày phát hành: 15/06

        ## Tính năng
        - Đồng bộ ghi chú
        - Xuất tệp PDF
        - Chế độ ngoại tuyến
        - In tài liệu

        ## Kiểm thử
        Nền tảng: macOS
        Trạng thái: Đang kiểm thử
        ""","""
        # Kế hoạch ra mắt
        Dự án: Ứng dụng ghi chú
        Phiên bản: 1.3.0
        Ngày phát hành: 20/06

        ## Tính năng
        - Đồng bộ ghi chú
        - Tìm kiếm toàn văn
        - Gắn thẻ ghi chú
        - Xuất tệp PDF
        - Chế độ ngoại tuyến

        ## Kiểm thử
        Nền tảng: macOS
        Trạng thái: Hoàn tất
        """)
        example = true
    }

    @objc func toggleLink() {
        linked.toggle()
        link.glyph = linked ? "link" : "link.badge.plus"
        link.tint = linked ? .teal : .muted
        link.look = linked ? .soft : .outline
        link.needsDisplay = true
        if linked { (focused === left ? right : left).scrollTo(focused.scrollY) }
    }
    private func showOptions() {
        let menu = NSMenu()
        for (text,flag,action) in [
            ("Bỏ qua khoảng trắng",options.ignoreWhitespace,#selector(toggleWhitespace)),
            ("Bỏ qua chữ hoa/thường",options.ignoreCase,#selector(toggleCase)),
            ("Cuộn đồng bộ",linked,#selector(toggleLink))] {
            let item = menu.addItem(withTitle:text,action:action,keyEquivalent:"")
            item.target = self
            item.state = flag ? .on : .off
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:settings.bounds.maxY+5),in:settings)
    }
    private func optionsChanged() {
        settings.tint = options == Options() ? .muted : .teal
        settings.look = options == Options() ? .outline : .soft
        settings.needsDisplay = true
        refresh()
    }
    @objc func toggleWhitespace() { options.ignoreWhitespace.toggle(); optionsChanged() }
    @objc func toggleCase() { options.ignoreCase.toggle(); optionsChanged() }

    @objc func openFocused() { pickFile(focused) }
    @objc func saveFocused() { saveFile(focused) }
    private func pickFile(_ pane:Pane) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Mở"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        load(url,into:pane)
    }
    func load(_ url:URL,into pane:Pane) {
        do {
            let data = try Data(contentsOf:url)
            let hasBOM = data.starts(with:[0xff,0xfe]) || data.starts(with:[0xfe,0xff])
            guard var str = String(data:data,encoding:hasBOM ? .utf16 : .utf8), !str.contains("\0") else {
                let alert = NSAlert()
                alert.messageText = "Không đọc được văn bản"
                alert.informativeText = "Hãy dùng tệp UTF-8 hoặc UTF-16 có BOM."
                alert.runModal()
                return
            }
            if str.first == "\u{feff}" { str.removeFirst() }
            window?.makeFirstResponder(pane.editor)
            pane.replace(str,undoable:true)
            pane.savedText = pane.text
            pane.name = url.lastPathComponent
            example = false
            refresh()
            pane.scrollTo(0)
        } catch { NSAlert(error:error).runModal() }
    }
    private func saveFile(_ pane:Pane) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = pane.name ?? (pane.isLeft ? "Ban-goc.txt" : "Ban-moi.txt")
        panel.prompt = "Lưu"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try pane.text.write(to:url,atomically:true,encoding:.utf8)
            pane.savedText = pane.text
            pane.name = url.lastPathComponent
        } catch { NSAlert(error:error).runModal() }
    }
}
