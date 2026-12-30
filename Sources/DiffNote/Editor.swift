import AppKit
import DiffCore

let lineHeight: CGFloat = 24
let topMargin: CGFloat = 12

private func rowRange(_ rect: NSRect, count: Int) -> Range<Int> {
    let start = max(0, Int((rect.minY-topMargin)/lineHeight))
    return start..<max(start, min(count, Int(rect.maxY/lineHeight)+1))
}

final class Editor: NSTextView {
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }
    var left = false
    var rows: [Row] = []
    var selectedRows: Range<Int>?
    var didFocus: () -> Void = {}
    var moveChange: (Int) -> Void = { _ in }
    var openFile: (URL) -> Void = { _ in }
    var topPadding: CGFloat = 0
    override var textContainerOrigin: NSPoint {
        var origin = super.textContainerOrigin
        origin.y += topPadding
        return origin
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { didFocus() }
        return ok
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 99 { moveChange(event.modifierFlags.contains(.shift) ? -1 : 1) }
        else { super.keyDown(with:event) }
    }
    override func insertText(_ string: Any, replacementRange: NSRange) {
        if let text = (string as? NSAttributedString)?.string ?? string as? String {
            super.insertText(normalized(text), replacementRange:replacementRange)
        } else { super.insertText(string, replacementRange:replacementRange) }
    }
    override func paste(_ sender: Any?) {
        if let text = NSPasteboard.general.string(forType:.string) {
            insertText(text, replacementRange:selectedRange())
        } else { NSSound.beep() }
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if sender.draggingPasteboard.types?.contains(.fileURL) == true { return .copy }
        return super.draggingEntered(sender)
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if sender.draggingPasteboard.types?.contains(.fileURL) == true { return .copy }
        return super.draggingUpdated(sender)
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let raw = sender.draggingPasteboard.string(forType:.fileURL), let url = URL(string:raw), url.isFileURL {
            openFile(url)
            return true
        }
        return super.performDragOperation(sender)
    }

    func index(_ row: Row) -> Int? { left ? row.left : row.right }
    func color(_ row: Row) -> NSColor {
        guard index(row) != nil else { return .dim }
        switch row.kind {
        case .added: return .plus
        case .deleted: return .minus
        case .changed: return .delta
        case .equal: return .dim
        }
    }

    override func draw(_ rect: NSRect) {
        defer { super.draw(rect) }
        rect.fill(.paper)
        for i in rowRange(rect, count:rows.count) {
            let row = rows[i]
            guard row.kind != .equal else { continue }
            let box = NSRect(x:rect.minX, y:topMargin + CGFloat(i)*lineHeight, width:rect.width, height:lineHeight)
            let ghost = index(row) == nil
            let shade = color(row)
            box.fill(shade.withAlphaComponent(ghost ? 0.07 : 0.11))
            if ghost {
                let path = NSBezierPath()
                for x in stride(from: floor(rect.minX/8)*8-lineHeight, through:rect.maxX, by:8) {
                    path.move(to:NSPoint(x:x, y:box.maxY))
                    path.line(to:NSPoint(x:x+lineHeight, y:box.minY))
                }
                shade.withAlphaComponent(0.13).setStroke()
                path.stroke()
            }
            if let selectedRows, selectedRows.contains(i) {
                if i == selectedRows.lowerBound {
                    NSRect(x:box.minX, y:box.minY, width:box.width, height:1).fill(.teal.withAlphaComponent(0.45))
                }
                if i == selectedRows.upperBound-1 {
                    NSRect(x:box.minX, y:box.maxY-1, width:box.width, height:1).fill(.teal.withAlphaComponent(0.45))
                }
            }
        }
    }
}

final class Gutter: FlippedView {
    weak var editor: Editor?
    var offset: CGFloat = 0
    override func draw(_ dirtyRect: NSRect) {
        bounds.fill(.subtle)
        NSRect(x:bounds.width-1, y:0, width:1, height:bounds.height).fill(.edge)
        guard let e = editor else { return }
        let font = NSFont.monospacedDigitSystemFont(ofSize:12, weight:.regular)
        for i in rowRange(bounds.offsetBy(dx:0, dy:offset), count:e.rows.count) {
            let row = e.rows[i]
            let y = topMargin + CGFloat(i)*lineHeight-offset
            guard let number = e.index(row) else { continue }
            let shade = e.color(row)
            if row.kind != .equal {
                NSRect(x:0,y:y,width:bounds.width,height:lineHeight).fill(shade.withAlphaComponent(0.12))
                let mark = row.kind == .added ? "+" : row.kind == .deleted ? "−" : "~"
                mark.draw(at:NSPoint(x:7,y:y+3), withAttributes:[.font:NSFont.monospacedSystemFont(ofSize:14,weight:.semibold),.foregroundColor:shade])
            }
            if e.selectedRows?.contains(i) == true {
                NSRect(x:0,y:y,width:3,height:lineHeight).fill(.teal)
            }
            let str = String(number+1)
            let attrs: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:shade]
            str.draw(at:NSPoint(x:bounds.width-str.size(withAttributes:attrs).width-10,y:y+5), withAttributes:attrs)
        }
    }
    override func scrollWheel(with event: NSEvent) { editor?.enclosingScrollView?.scrollWheel(with:event) }
}

final class Pane: Tile, NSTextViewDelegate, NSLayoutManagerDelegate {
    let editor: Editor
    let scroll = NSScrollView()
    let gutter = Gutter()
    let badge = Tile()
    let letter: NSTextField
    let heading: NSTextField
    let stats = label("",12,.regular,.muted)
    let cursor = label("",12,.regular,.muted,.right)
    let open = ActionButton("folder", "", "Mở tệp")
    let paste = ActionButton("doc.on.clipboard", "", "Dán thay nội dung")
    let copyAll = ActionButton("doc.on.doc", "", "Sao chép toàn bộ")
    let save = ActionButton("square.and.arrow.down", "", "Lưu thành tệp…")
    let hint = label("Nhập văn bản hoặc kéo tệp vào đây",14,.medium,.muted,.center)
    let emptyIcon = NSImageView()
    let quickPaste = ActionButton("doc.on.clipboard", "Dán", "Dán từ bộ nhớ tạm", .soft)
    let quickOpen = ActionButton("folder", "Mở tệp", "Chọn tệp văn bản", .outline)
    let line1 = Tile(), line2 = Tile()
    let isLeft: Bool
    var savedText = ""
    var hasChanges: Bool { text != savedText }
    var name: String? { didSet { updateName() } }
    var changed: () -> Void = {}
    var selectionChanged: (Int) -> Void = { _ in }
    var scrolled: () -> Void = {}
    var doc = Document("")
    private var spacing: [Int:CGFloat] = [:]
    private var applying = false
    private var bodyHeight: CGFloat = 0
    var text: String { editor.string }
    var scrollY: CGFloat { scroll.contentView.bounds.minY }

    init(left: Bool) {
        isLeft = left
        letter = label(left ? "A" : "B", 13,.bold,left ? .blue : .teal,.center)
        heading = label("",14,.semibold)
        let storage = NSTextStorage()
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        let container = NSTextContainer(size:NSSize(width:10_000_000,height:CGFloat.greatestFiniteMagnitude))
        manager.addTextContainer(container)
        editor = Editor(frame:NSRect(x:0,y:0,width:400,height:400), textContainer:container)
        super.init(frame:.zero)
        radius = 12
        border = .edge
        updateName()
        let accent: NSColor = left ? .blue : .teal
        badge.color = accent.withAlphaComponent(0.11)
        badge.radius = 6
        badge.addSubview(letter)
        quickPaste.tint = .teal
        quickPaste.run = { [weak self] in self?.paste.run() }
        quickOpen.run = { [weak self] in self?.open.run() }
        emptyIcon.image = symbol(left ? "doc.text" : "doc.badge.plus", 32, accent)
        emptyIcon.contentTintColor = accent
        line1.color = .edge
        line2.color = .edge
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.verticalScrollElasticity = .none
        scroll.horizontalScrollElasticity = .none
        scroll.lineScroll = lineHeight
        editor.left = left
        editor.isRichText = false
        editor.allowsUndo = true
        editor.isHorizontallyResizable = true
        editor.isVerticallyResizable = true
        editor.maxSize = NSSize(width:10_000_000,height:CGFloat.greatestFiniteMagnitude)
        editor.autoresizingMask = [.width]
        container.widthTracksTextView = false
        container.heightTracksTextView = false
        container.lineFragmentPadding = 0
        editor.textContainerInset = NSSize(width:12,height:topMargin)
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = lineHeight
        style.maximumLineHeight = lineHeight
        style.lineBreakMode = .byClipping
        style.tabStops = []
        style.defaultTabInterval = 34
        editor.defaultParagraphStyle = style
        editor.font = .monospacedSystemFont(ofSize:14, weight:.regular)
        editor.textColor = .ink
        editor.insertionPointColor = .teal
        editor.drawsBackground = false
        editor.typingAttributes = [.paragraphStyle:style, .font:editor.font!, .foregroundColor:NSColor.ink]
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isGrammarCheckingEnabled = false
        editor.usesFindBar = false
        editor.setAccessibilityLabel(left ? "Bản gốc" : "Bản mới")
        editor.registerForDraggedTypes(editor.registeredDraggedTypes + [.fileURL])
        editor.delegate = self
        manager.delegate = self
        scroll.documentView = editor
        gutter.editor = editor
        add(badge,heading,open,paste,copyAll,save,scroll,gutter,line1,line2,stats,cursor,emptyIcon,hint,quickPaste,quickOpen)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self,selector:#selector(didScroll),
            name:NSView.boundsDidChangeNotification,object:scroll.contentView)
    }
    required init?(coder:NSCoder) { fatalError() }

    private func updateName() {
        let prefix = isLeft ? "Bản gốc" : "Bản mới"
        heading.stringValue = prefix + (name.map { "  ·  " + $0 } ?? "")
        heading.toolTip = heading.stringValue
    }
    func showHint(_ show: Bool) {
        for view in [emptyIcon,hint,quickOpen,quickPaste] { view.isHidden = !show }
    }
    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height
        let gw = max(52, 30 + CGFloat(String(doc.lines.count).count)*8)
        badge.place(15,12,25,25)
        letter.place(0,4,25,18)
        heading.place(50,15,w-202,20)
        for (i,button) in [open,paste,copyAll,save].enumerated() {
            button.place(w-142+CGFloat(i)*33,10,30,30)
        }
        line1.place(1,49,w-2,1)
        scroll.place(1+gw,50,w-2-gw,h-85)
        gutter.place(1,50,gw,h-85)
        line2.place(1,h-35,w-2,1)
        stats.place(15,h-25,w-162,17)
        cursor.place(w-148,h-25,132,17)
        let x = floor(w/2), y = floor(h/2)
        emptyIcon.place(x-25,y-66,50,46)
        hint.place(8,y-7,w-16,22)
        quickPaste.place(x-91,y+32,80,32)
        quickOpen.place(x-1,y+32,92,32)
        resizeEditor()
    }
    private func resizeEditor() {
        let size = scroll.contentSize
        guard size.width > 1 else { return }
        let minSize = NSSize(width:size.width, height:max(size.height,bodyHeight))
        editor.minSize = minSize
        let used = editor.layoutManager!.usedRect(for:editor.textContainer!)
        editor.setFrameSize(NSSize(width:max(ceil(used.width)+26,minSize.width),height:minSize.height))
    }
    @objc private func didScroll() {
        gutter.offset = scrollY
        gutter.needsDisplay = true
        scrolled()
    }
    func scrollTo(_ y: CGFloat) {
        let clamped = max(0,min(y,editor.frame.height-scroll.contentSize.height))
        if abs(scrollY-clamped) > 0.1 {
            scroll.contentView.scroll(to:NSPoint(x:scroll.contentView.bounds.minX,y:clamped))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
                       lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
                       in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange) -> Bool {
        baselineOffset.pointee -= 3
        return true
    }

    func layoutManager(_ layoutManager:NSLayoutManager, paragraphSpacingAfterGlyphAt glyphIndex:Int,
                       withProposedLineFragmentRect rect:NSRect) -> CGFloat {
        spacing[layoutManager.characterIndexForGlyph(at:glyphIndex)] ?? 0
    }

    func display(_ result: Comparison) {
        applying = true
        defer { applying = false }
        doc = isLeft ? result.left : result.right
        editor.rows = result.rows
        var gaps: [Int:CGFloat] = [:]
        var padding: CGFloat = 0
        var previous = -1
        for (i,row) in result.rows.enumerated() {
            guard let line = editor.index(row) else { continue }
            let gap = CGFloat(i-previous-1)*lineHeight
            if gap > 0 {
                if line == 0 { padding = gap }
                else { gaps[doc.starts[line]-1] = gap }
            }
            previous = i
        }
        let manager = editor.layoutManager!
        let full = NSRange(location:0,length:(text as NSString).length)
        if spacing != gaps || editor.topPadding != padding {
            spacing = gaps
            editor.topPadding = padding
            manager.invalidateLayout(forCharacterRange:full,actualCharacterRange:nil)
        }
        manager.removeTemporaryAttribute(.backgroundColor,forCharacterRange:full)
        let highlights = isLeft ? result.leftHighlights : result.rightHighlights
        let shade: NSColor = isLeft ? .minus : .plus
        for range in highlights {
            manager.addTemporaryAttribute(.backgroundColor,value:shade.withAlphaComponent(0.26),forCharacterRange:range)
        }
        bodyHeight = CGFloat(result.rows.count)*lineHeight + topMargin*2
        manager.ensureLayout(for:editor.textContainer!)
        resizeEditor()
        editor.needsDisplay = true
        gutter.needsDisplay = true
        needsLayout = true
        stats.stringValue = "\(doc.lines.count) dòng    ·    \(text.count) ký tự"
        save.isEnabled = !text.isEmpty
        copyAll.isEnabled = !text.isEmpty
        updateCursor()
    }
    func replace(_ value: String, undoable: Bool) {
        applying = true
        let range = NSRange(location:0,length:(text as NSString).length)
        if undoable {
            editor.breakUndoCoalescing()
            editor.insertText(value,replacementRange:range)
            editor.breakUndoCoalescing()
        } else {
            editor.breakUndoCoalescing()
            editor.undoManager?.removeAllActions()
            editor.string = normalized(value)
        }
        editor.setSelectedRange(NSRange(location:0,length:0))
        applying = false
    }
    func textDidChange(_ notification: Notification) {
        if !applying { changed() }
    }
    func textViewDidChangeSelection(_ notification: Notification) {
        guard !applying else { return }
        updateCursor()
    }
    private func updateCursor() {
        let location = editor.selectedRange().location
        var lo = 0, hi = doc.starts.count
        while lo < hi {
            let mid = (lo+hi)/2
            if doc.starts[mid] <= location { lo = mid+1 } else { hi = mid }
        }
        let column = lo == 0 ? 1 : location-doc.starts[lo-1]+1
        cursor.stringValue = "Dòng \(max(1,lo))   Cột \(column)"
        if !applying && lo > 0 { selectionChanged(lo-1) }
    }
}
