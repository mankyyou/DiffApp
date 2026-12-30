import AppKit

extension NSColor {
    convenience init(hex: Int) {
        self.init(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    static func themed(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        }
    }

    static let canvas = themed(0xF2F5F8, 0x171A20)
    static let paper = themed(0xFFFFFF, 0x20242C)
    static let subtle = themed(0xF8FAFC, 0x242934)
    static let edge = themed(0xDCE2E9, 0x393F4B)
    static let ink = themed(0x1C283B, 0xEEF3FA)
    static let muted = themed(0x546278, 0xB4C0D1)
    static let dim = themed(0x8692A5, 0x929FB1)
    static let teal = themed(0x007968, 0x55D9BF)
    static let tealFill = themed(0x007D70, 0x007C70)
    static let blue = themed(0x375EC2, 0x90AFFE)
    static let plus = themed(0x0D8053, 0x69DFAB)
    static let minus = themed(0xC03753, 0xFF8CA1)
    static let delta = themed(0xA15B04, 0xF3BD62)
}

extension NSRect {
    func fill(_ color: NSColor, _ radius: CGFloat = 0, border: NSColor? = nil) {
        color.setFill()
        NSBezierPath(roundedRect: self, xRadius: radius, yRadius: radius).fill()
        if let border {
            border.setStroke()
            NSBezierPath(roundedRect: insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius).stroke()
        }
    }
}

func label(_ text: String, _ size: CGFloat = 13, _ weight: NSFont.Weight = .regular,
           _ tint: NSColor = .ink, _ alignment: NSTextAlignment = .left) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = tint
    field.alignment = alignment
    field.lineBreakMode = .byTruncatingMiddle
    return field
}

func symbol(_ name: String, _ size: CGFloat, _ tint: NSColor) -> NSImage? {
    let config = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
        .applying(.init(paletteColors: [tint]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
}

class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

class Tile: FlippedView {
    var color: NSColor = .paper
    var border: NSColor?
    var radius: CGFloat = 0
    override func draw(_ dirtyRect: NSRect) { bounds.fill(color, radius, border: border) }
}

final class ActionButton: NSButton {
    enum Look { case plain, outline, primary, soft }
    var glyph: String
    var look: Look
    var tint: NSColor = .muted
    var run: () -> Void = {}
    private var hover = false
    private var tracking: NSTrackingArea?

    init(_ glyph: String, _ title: String = "", _ tip: String, _ look: Look = .plain) {
        self.glyph = glyph
        self.look = look
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        toolTip = tip
        setAccessibilityLabel(tip)
        target = self
        action = #selector(trigger)
        font = .systemFont(ofSize: 13, weight: .medium)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func trigger() { run() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect,.activeInKeyWindow,.mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hover = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hover = false; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        let active = hover && isEnabled
        var fg: NSColor = look == .primary ? .white : tint
        if !isEnabled { fg = fg.withAlphaComponent(0.35) }
        switch look {
        case .primary: bounds.fill(.tealFill, 8)
        case .outline: bounds.fill(.paper, 7, border: .edge)
        case .soft: bounds.fill(tint.withAlphaComponent(0.09), 7)
        case .plain: break
        }
        if active || isHighlighted {
            bounds.fill(fg.withAlphaComponent(isHighlighted ? 0.17 : 0.08), 7)
        }
        let attr: [NSAttributedString.Key:Any] = [.font:font!, .foregroundColor:fg]
        let size = title.size(withAttributes: attr)
        let icon = symbol(glyph, title.isEmpty ? 14 : 13, fg)
        let iw = icon?.size.width ?? 0
        let gap: CGFloat = title.isEmpty || iw == 0 ? 0 : 6
        let x = round((bounds.width-iw-gap-size.width)/2)
        if let icon {
            icon.draw(in: NSRect(x:x, y:round((bounds.height-icon.size.height)/2), width:iw, height:icon.size.height),
                      from: .zero, operation: .sourceOver, fraction:1, respectFlipped:true, hints:nil)
        }
        title.draw(at: NSPoint(x: x+iw+gap, y: round((bounds.height-size.height)/2)), withAttributes: attr)
    }
}

extension NSView {
    func place(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        let rect = NSRect(x:x, y:y, width:max(0,w), height:max(0,h))
        if frame != rect { frame = rect }
    }

    func add(_ views: NSView...) { views.forEach { addSubview($0) } }
}
