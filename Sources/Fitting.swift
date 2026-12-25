import AppKit

private let ink = rgb(0x20221f)
private let paper = rgb(0xf8f7f3)

private func textAt(
    _ title: String, _ rect: NSRect, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor,
    center: Bool = false
) {
    let p = NSMutableParagraphStyle()
    p.alignment = center ? .center : .left
    p.lineBreakMode = .byTruncatingTail
    (title as NSString).draw(
        in: rect,
        withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
            .paragraphStyle: p,
        ])
}

class ActionButton: NSButton {
    override var isFlipped: Bool { false }
    var run: (() -> Void)?
    var fillColor = rgb(0xffffff)
    var textColor = ink
    var glyph: String?
    var radius: CGFloat = 10
    var fontSize: CGFloat = 13
    init(_ title: String, _ frame: NSRect, _ run: (() -> Void)? = nil) {
        super.init(frame: frame)
        self.title = title
        self.run = run
        target = self
        action = #selector(fire)
        focusRingType = .exterior
        isBordered = false
        setButtonType(.momentaryChange)
        setAccessibilityLabel(title)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func fire() { run?() }
    override func draw(_ rect: NSRect) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        (isHighlighted ? fillColor.blended(withFraction: 0.16, of: .gray)! : fillColor).setFill()
        path.fill()
        rgb(0x201606, 0.09).setStroke()
        path.stroke()
        if let glyph = glyph,
            let icon = NSImage(systemSymbolName: glyph, accessibilityDescription: title)?
                .withSymbolConfiguration(.init(pointSize: fontSize, weight: .semibold))
        {
            icon.isTemplate = false
            let r = NSRect(
                x: bounds.midX - icon.size.width / 2, y: bounds.midY - icon.size.height / 2,
                width: icon.size.width, height: icon.size.height)
            let context = NSGraphicsContext.current!.cgContext
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            icon.draw(in: r)
            textColor.setFill()
            r.fill(using: .sourceIn)
            context.endTransparencyLayer()
        } else {
            textAt(
                title,
                NSRect(
                    x: 2, y: bounds.midY - fontSize * 0.73, width: bounds.width - 4, height: fontSize * 1.36),
                fontSize, .semibold, textColor, center: true)
        }
    }
}

final class ChoiceButton: ActionButton {
    let item: Item
    let store: Wardrobe
    var look: Look { didSet { needsDisplay = true } }
    init(_ item: Item, _ store: Wardrobe, _ look: Look, _ frame: NSRect) {
        self.item = item
        self.store = store
        self.look = look
        super.init(item.name, frame)
        toolTip = item.artist.isEmpty ? item.name : item.name + "　·　" + item.artist
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ rect: NSRect) {
        let active = look[item.kind] == item.id
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
        (active ? rgb(0xffebd9) : isHighlighted ? rgb(0xe8e6df) : .white).setFill()
        shape.fill()
        (active ? rgb(0xed7522) : rgb(0xe5e3dc)).setStroke()
        shape.lineWidth = active ? 2 : 1
        shape.stroke()
        let h = bounds.height - 33
        var option = look
        option[item.kind] = item.id
        NSGraphicsContext.saveGraphicsState()
        let box = NSRect(x: 3, y: 26, width: bounds.width - 6, height: h)
        box.clip()
        switch item.kind {
        case .expression:
            option.pin = "none"
            let size = h * 2.41
            store.draw(
                option, in: NSRect(x: bounds.midX - size / 2, y: box.maxY - size, width: size, height: size))
        case .outfit:
            let size = h * 1.74
            store.draw(
                option, in: NSRect(x: bounds.midX - size / 2, y: box.minY - 2, width: size, height: size))
        case .pin:
            if item.id == "none" {
                let circle = NSBezierPath(
                    ovalIn: NSRect(x: bounds.midX - 13, y: box.midY - 13, width: 26, height: 26))
                circle.move(to: NSPoint(x: bounds.midX - 9, y: box.midY - 9))
                circle.line(to: NSPoint(x: bounds.midX + 9, y: box.midY + 9))
                circle.lineWidth = 2
                rgb(0x96948d).setStroke()
                circle.stroke()
            } else {
                item.draw(NSRect(x: bounds.midX - 32, y: box.midY - 22, width: 64, height: 44), sample: true)
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        textAt(
            item.name, NSRect(x: 5, y: 6, width: bounds.width - 10, height: 16), 12, active ? .bold : .medium,
            ink, center: true)
        if active {
            let x = bounds.width - 14
            let y = bounds.height - 14
            rgb(0xe6620e).setFill()
            NSBezierPath(ovalIn: NSRect(x: x - 7, y: y - 7, width: 14, height: 14)).fill()
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: x - 3, y: y))
            tick.line(to: NSPoint(x: x - 1, y: y - 2))
            tick.line(to: NSPoint(x: x + 3, y: y + 2))
            tick.lineWidth = 1.5
            tick.lineCapStyle = .round
            NSColor.white.setStroke()
            tick.stroke()
        }
    }
}

private final class Shelf: NSView { override var isFlipped: Bool { true } }
private final class Stage: NSView {
    let store: Wardrobe
    var look: Look { didSet { needsDisplay = true } }
    init(_ store: Wardrobe, _ look: Look, _ frame: NSRect) {
        self.store = store
        self.look = look
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ rect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18)
        path.addClip()
        NSGradient(starting: rgb(0xfbead4), ending: rgb(0xffb269))!.draw(in: bounds, angle: -90)
        textAt(
            "81", NSRect(x: 6, y: bounds.height - 206, width: bounds.width, height: 220), 184, .black,
            rgb(0xffffff, 0.45), center: true)
        let size = bounds.width * 1.26
        store.draw(look, in: NSRect(x: (bounds.width - size) / 2, y: 0, width: size, height: size))
    }
}
private final class RoomCanvas: NSView {
    override func draw(_ rect: NSRect) {
        paper.setFill()
        bounds.fill()
        textAt("试衣间", NSRect(x: 24, y: bounds.height - 51, width: 175, height: 31), 24, .bold, ink)
        textAt(
            "81   /   DESK", NSRect(x: 114, y: bounds.height - 47, width: 140, height: 18), 12, .heavy,
            rgb(0xad5215))
        rgb(0xe4e1da).setFill()
        NSRect(x: 24, y: 68, width: bounds.width - 48, height: 1).fill()
    }
}
final class FittingRoom: NSWindow {
    let store: Wardrobe
    private(set) var look: Look
    private let stage: Stage
    private(set) var cards = [ChoiceButton]()
    let link = NSButton(checkboxWithTitle: "表情跟随气泡", target: nil, action: nil)
    let save = ActionButton("保存搭配", NSRect(x: 520, y: 16, width: 112, height: 36))
    let cancel = ActionButton("取消", NSRect(x: 438, y: 16, width: 72, height: 36))
    let reset = ActionButton("恢复默认", NSRect(x: 540, y: 493, width: 92, height: 29))
    let folder = ActionButton("素材文件夹", NSRect(x: 24, y: 16, width: 104, height: 36))
    let reload = ActionButton("刷新素材", NSRect(x: 138, y: 16, width: 89, height: 36))
    var commit: ((Look) -> Void)?
    init(_ store: Wardrobe, _ current: Look) {
        self.store = store
        look = current
        stage = Stage(store, current, NSRect(x: 24, y: 88, width: 264, height: 392))
        let canvas = RoomCanvas(frame: NSRect(x: 0, y: 0, width: 656, height: 544))
        super.init(
            contentRect: canvas.bounds, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        title = "81 Desk"
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        backgroundColor = paper
        appearance = NSAppearance(named: .aqua)
        animationBehavior = .none
        isMovableByWindowBackground = true
        level = .floating
        contentView = canvas
        canvas.addSubview(stage)
        let scroll = NSScrollView(frame: NSRect(x: 310, y: 82, width: 332, height: 402))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        let grid = Shelf()
        var y: CGFloat = 0
        for kind in Slot.allCases {
            let items = store.choices(kind)
            let columns = items.count > 3 ? 4 : 3
            let cell = CGFloat(330) / CGFloat(columns)
            let label = items.count > 3 ? kind.label + "  ·  " + String(items.count) : kind.label
            let title = NSTextField(labelWithString: label)
            title.font = .systemFont(ofSize: 14, weight: .bold)
            title.textColor = ink
            title.frame = NSRect(x: 2, y: y, width: 175, height: 21)
            grid.addSubview(title)
            if kind == .expression {
                link.target = self
                link.action = #selector(toggleLink)
                link.font = .systemFont(ofSize: 12, weight: .medium)
                link.state = current.followsSpeech ? .on : .off
                link.toolTip = "开启时，点出一句话会显示对应的静态表情。收起气泡后恢复所选表情。"
                link.sizeToFit()
                link.setFrameOrigin(NSPoint(x: 322 - link.frame.width, y: y - 1))
                grid.addSubview(link)
            }
            y += 25
            for (i, item) in items.enumerated() {
                let card = ChoiceButton(
                    item, store, look,
                    NSRect(
                        x: CGFloat(i % columns) * cell, y: y + CGFloat(i / columns) * 103, width: cell - 8,
                        height: 94))
                card.run = { [weak self] in self?.choose(item) }
                cards.append(card)
                grid.addSubview(card)
            }
            y += CGFloat((items.count + columns - 1) / columns) * 103 + 8
        }
        grid.frame = NSRect(x: 0, y: 0, width: 322, height: max(y - 9, 402))
        scroll.documentView = grid
        canvas.addSubview(scroll)
        for button in [save, cancel, reset, folder, reload] { canvas.addSubview(button) }
        save.fillColor = ink
        save.textColor = .white
        save.keyEquivalent = "\r"
        cancel.keyEquivalent = "\u{1b}"
        save.run = { [weak self] in
            guard let self = self else { return }
            self.commit?(self.look)
            self.close()
        }
        cancel.run = { [weak self] in self?.close() }
        reset.run = { [weak self] in self?.update(Look()) }
        center()
    }
    func setFollowsSpeech(_ value: Bool) {
        look.followsSpeech = value
        link.state = value ? .on : .off
    }
    @objc private func toggleLink() { setFollowsSpeech(link.state == .on) }
    private func choose(_ item: Item) {
        var next = look
        next[item.kind] = item.id
        update(next)
    }
    private func update(_ next: Look) {
        look = next
        link.state = next.followsSpeech ? .on : .off
        stage.look = next
        for card in cards {
            card.look = next
            card.setAccessibilityValue(next[card.item.kind] == card.item.id)
        }
    }
}
