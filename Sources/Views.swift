import AppKit

func rgb(_ hex: Int, _ opacity: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: opacity)
}

final class Speech: NSView {
    override var isFlipped: Bool { true }
    var line: Line? {
        didSet {
            needsDisplay = true
            needsLayout = true
        }
    }
    let closeButton = ActionButton("关闭气泡", NSRect(x: 0, y: 0, width: 21, height: 21))
    override init(frame: NSRect) {
        super.init(frame: frame)
        closeButton.glyph = "xmark"
        closeButton.fillColor = rgb(0xf0eee8)
        closeButton.fontSize = 10
        closeButton.radius = 11
        closeButton.toolTip = "关闭气泡"
        addSubview(closeButton)
    }
    required init?(coder: NSCoder) { fatalError() }
    var clicked: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { clicked?() }
    private func text(
        _ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, width: CGFloat, max: CGFloat
    ) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 1.2
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineBreakStrategy = .pushOut
        var fontSize = size
        while true {
            let attr = NSAttributedString(
                string: s,
                attributes: [
                    .font: NSFont.systemFont(ofSize: fontSize, weight: weight),
                    .foregroundColor: color, .paragraphStyle: paragraph,
                ])
            if fontSize <= 10 || measure(attr, width) <= max { return attr }
            fontSize -= 0.5
        }
    }
    private func measure(_ t: NSAttributedString, _ width: CGFloat) -> CGFloat {
        ceil(
            t.boundingRect(
                with: NSSize(width: width, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading]
            ).height) + 1
    }
    private func layoutFor(_ l: Line) -> (NSAttributedString, NSAttributedString, CGFloat, CGFloat, CGFloat) {
        let width = bounds.width - 38
        let black = rgb(0x21231f)
        var body = text(
            l.text, size: l.text.count < 38 ? 16 : 14, weight: .semibold, color: black, width: width, max: 55)
        // Keep a short punchline together if it fits a single line at the normal reading size.
        if body.size().width > width && l.text.count < 38 {
            let compact = text(l.text, size: 14, weight: .semibold, color: black, width: width, max: 55)
            if compact.size().width <= width { body = compact }
        }
        let sub = text(l.detail, size: 12, weight: .regular, color: rgb(0x54554f), width: width, max: 32)
        let h1 = measure(body, width)
        let h2: CGFloat = l.detail.isEmpty ? 0 : measure(sub, width) + 5
        let height = 46 + h1 + h2
        let top = bounds.height - height - 16

        return (body, sub, h1, h2, top)
    }
    override func layout() {
        super.layout()
        if let line = line {
            closeButton.setFrameOrigin(NSPoint(x: bounds.width - 36, y: layoutFor(line).4 + 8))
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let l = line else { return }
        let (body, sub, h1, h2, top) = layoutFor(l)
        let height = bounds.height - top - 16
        let width = bounds.width - 38
        let kind = l.type == "aside" ? rgb(0x704487) : l.type == "news" ? rgb(0x146049) : rgb(0xa7460e)
        let small = text(l.label, size: 10, weight: .bold, color: kind, width: 96, max: 15)
        let name = text(
            l.context + (l.source == nil ? "" : " ↗"), size: 10, weight: .medium, color: rgb(0x69675d),
            width: width - 110, max: 15)
        let r = NSRect(x: 6, y: top, width: bounds.width - 12, height: height)
        let shell = NSBezierPath(roundedRect: r, xRadius: 16, yRadius: 16)
        let m = r.midX
        shell.move(to: NSPoint(x: m + 6, y: r.maxY - 1))
        shell.line(to: NSPoint(x: m + 3, y: r.maxY + 12))
        shell.curve(
            to: NSPoint(x: m - 13, y: r.maxY - 1), controlPoint1: NSPoint(x: m + 3, y: r.maxY + 12),
            controlPoint2: NSPoint(x: m - 9, y: r.maxY + 9))
        shell.close()
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 4
        shadow.shadowColor = rgb(0x120e05, 0.20)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        rgb(0xfffdf7).setFill()
        shell.fill()
        NSGraphicsContext.restoreGraphicsState()
        let x: CGFloat = 19
        let badge = NSRect(x: x, y: top + 10, width: ceil(small.size().width) + 12, height: 17)
        kind.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: badge, xRadius: 5, yRadius: 5).fill()
        small.draw(at: NSPoint(x: x + 6, y: top + 12))
        name.draw(
            in: NSRect(
                x: bounds.width - x - 25 - min(width - 110, ceil(name.size().width) + 1), y: top + 12,
                width: width - 110, height: 17))
        let opts: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        body.draw(with: NSRect(x: x, y: top + 33, width: width, height: h1 + 4), options: opts, context: nil)
        if h2 > 0 {
            sub.draw(
                with: NSRect(x: x, y: top + 38 + h1, width: width, height: h2 + 4), options: opts,
                context: nil)
        }
    }
}

final class Portrait: NSView {
    var store: Wardrobe? { didSet { needsDisplay = true } }
    var look = Look() { didSet { needsDisplay = true } }
    var action: ((String) -> Void)?
    var popup: ((NSEvent) -> Void)?
    private var start = NSPoint.zero, origin = NSPoint.zero
    private var moved = false
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ rect: NSRect) {
        store?.draw(look, in: bounds)
    }
    override func mouseDown(with e: NSEvent) {
        if e.modifierFlags.contains(.control) {
            popup?(e)
            return
        }
        start = NSEvent.mouseLocation
        origin = window?.frame.origin ?? .zero
        moved = false
    }
    override func mouseDragged(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        let dx = p.x - start.x
        let dy = p.y - start.y
        if moved || hypot(dx, dy) > 3 {
            moved = true
            window?.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
        }
    }
    override func mouseUp(with e: NSEvent) {
        if !e.modifierFlags.contains(.control) { action?(moved ? "drag" : "tap") }
    }
    override func rightMouseDown(with e: NSEvent) { popup?(e) }
}

final class PetWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    let speech = Speech()
    let person = Portrait()
    let fitting = ActionButton("试衣间", NSRect(x: 0, y: 0, width: 30, height: 30))
    private var expiry: Timer?
    init(size: CGFloat) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: size + 168),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        hasShadow = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        contentView?.addSubview(person)
        contentView?.addSubview(speech)
        fitting.fillColor = rgb(0xfffdf7)
        fitting.radius = 15
        fitting.glyph = "tshirt"
        fitting.toolTip = "打开试衣间"
        contentView?.addSubview(fitting)
        speech.closeButton.run = { [weak self] in self?.dismiss() }
        speech.isHidden = true
        resize(size)
    }
    func resize(_ h: CGFloat) {
        let w = max(270, h)
        let origin = NSPoint(x: frame.midX - w / 2, y: frame.minY)
        setFrame(NSRect(origin: origin, size: NSSize(width: w, height: h + 166)), display: true)
        person.frame = NSRect(x: (w - h) / 2, y: 0, width: h, height: h)
        fitting.setFrameOrigin(NSPoint(x: w / 2 + 0.244 * h, y: h - 45))
        speech.frame = NSRect(x: (w - 266) / 2, y: h, width: 266, height: 166)
    }
    func clampToScreen(reset: Bool = false) {
        guard let screen = (reset ? NSScreen.main : self.screen) ?? NSScreen.main else { return }
        let s = screen.visibleFrame
        let x = reset ? s.maxX - frame.width - 10 : max(s.minX, min(s.maxX - frame.width, frame.minX))
        let y = reset ? s.minY : max(s.minY, min(s.maxY - frame.height, frame.minY))
        setFrameOrigin(NSPoint(x: x, y: y))
    }
    func dismiss() {
        expiry?.invalidate()
        speech.isHidden = true
        speech.line = nil
    }
    func show(_ line: Line) {
        expiry?.invalidate()
        speech.line = line
        speech.toolTip = line.source != nil ? "点击查看出处" : "点击人物换一句"
        let first = speech.isHidden
        speech.isHidden = false
        if first && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            speech.alphaValue = 0
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                speech.animator().alphaValue = 1
            }
        } else {
            speech.alphaValue = 1
        }
        if let expires = line.expires {
            let life = expires / 1000 - Date().timeIntervalSince1970
            if life <= 0 {
                dismiss()
                return
            }
            expiry = Timer.scheduledTimer(withTimeInterval: life, repeats: false) { [weak self] _ in
                self?.dismiss()
            }
        }
    }
}
