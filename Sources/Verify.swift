import AppKit

// A common scale and outfit make accidental changes to the upper face easy to spot.
private final class ExpressionPreview: NSView {
    let store: Wardrobe
    let ids = ["original", "smile", "blank", "direct"]
    var outfit = "race" { didSet { needsDisplay = true } }
    init(_ store: Wardrobe) {
        self.store = store
        super.init(frame: NSRect(x: 0, y: 0, width: 804, height: 220))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirty: NSRect) {
        rgb(0xf8f7f3).setFill()
        bounds.fill()
        for (i, id) in ids.enumerated() {
            NSGraphicsContext.saveGraphicsState()
            let box = NSRect(x: CGFloat(i) * 198 + 10, y: 10, width: 190, height: 200)
            let clip = NSBezierPath(roundedRect: box, xRadius: 13, yRadius: 13)
            clip.addClip()
            rgb(0xffdec2).setFill()
            clip.fill()
            let side: CGFloat = 430
            store.draw(
                Look(expression: id, outfit: outfit),
                in: NSRect(x: box.midX - side / 2, y: box.maxY - side - 10, width: side, height: side))
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

// Render views in off-screen panels. These previews never read the desktop.
func verify() {
    let library = Library(useOverrides: false)
    let panel = PetWindow(size: 242)
    let out = URL(fileURLWithPath: CommandLine.arguments.last!)
    let store = Wardrobe(local: nil)
    precondition(
        store.skipped.isEmpty && Slot.allCases.allSatisfy { store.choices($0).count >= 3 },
        "Invalid packs: \(store.skipped)")
    panel.person.store = store
    precondition(!panel.isOpaque && panel.isFloatingPanel && !panel.canBecomeKey)
    precondition(!panel.isVisible && !panel.hasShadow && panel.speech.isHidden)
    @discardableResult
    func save(_ view: NSView, _ name: String, scale: CGFloat = 2) -> NSBitmapImageRep {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let rect = view.bounds
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(rect.width * scale), pixelsHigh: Int(rect.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = rect.size
        view.cacheDisplay(in: rect, to: rep)
        let bytes = rep.representation(using: .png, properties: [:])!
        if !name.isEmpty { try! bytes.write(to: out.appendingPathComponent(name + ".png")) }
        return rep
    }
    let preview = ExpressionPreview(store)
    let sheet = NSPanel(contentRect: preview.bounds, styleMask: .borderless, backing: .buffered, defer: false)
    sheet.contentView = preview
    for outfit in ["race", "hoodie", "puffer"] {
        preview.outfit = outfit
        let sheet = save(preview, outfit == "race" ? "expressions" : "", scale: 1)
        if outfit == "race" { save(preview, "expressions-hd") }
        // In the contact sheet the same 430 pt portrait repeats every 198 pt.
        let pixels = sheet.bitmapData!
        func sameRegion(_ rows: Range<Int>, _ left: Int, _ right: Int) -> Bool {
            rows.allSatisfy { y in
                let ptr = pixels.advanced(by: y * sheet.bytesPerRow + 4 * 54)
                return memcmp(ptr.advanced(by: 4 * 198 * left), ptr.advanced(by: 4 * 198 * right), 104 * 4)
                    == 0
            }
        }
        for (a, b) in [(0, 1), (0, 2), (1, 2)] {
            precondition(sameRegion(93..<127, a, b), "Built-in brow or eye pixels changed")
            precondition(!sameRegion(151..<180, a, b), "Missing expression")
        }
        precondition(!sameRegion(114..<127, 0, 3), "Direct portrait still has the original gaze")
        precondition(
            sameRegion(90..<111, 0, 3) && sameRegion(133..<208, 0, 3), "New gaze changed brows or lower face")
        print(outfit, "verified 3 existing expressions and direct eye contact with unchanged brows and mouth")
    }
    let hoodie = Look(expression: "direct", outfit: "hoodie", pin: "koala")
    let puffer = Look(expression: "blank", outfit: "puffer", pin: "star")
    save(panel.contentView!, "idle")
    func sample(_ look: Look, _ name: String, _ line: Line) {
        panel.person.look = look
        panel.show(line, fadeBubble: false)
        precondition(panel.person.visibleLook.expression == line.expression)
        precondition(
            panel.person.visibleLook.outfit == look.outfit && panel.person.visibleLook.pin == look.pin)
        let rendered = save(panel.contentView!, name)
        panel.speech.line = Line(
            id: line.id, type: "test", label: "Hidden metadata", context: "Second source", text: line.text,
            detail: line.detail, url: nil, expires: nil)
        let alternate = save(panel.contentView!, "")
        precondition(
            rendered.tiffRepresentation == alternate.tiffRepresentation, "Metadata leaked into bubble")
        panel.speech.line = line
        print(name, line.label, line.text, panel.person.visibleLook.expression)
        panel.dismiss()
        precondition(panel.person.visibleLook == look)
    }
    let quote = library.pick()!
    let tap = library.pick("tap")!
    let drag = library.pick("drag")!
    sample(Look(), "race", quote)
    sample(hoodie, "hoodie", tap)
    sample(puffer, "puffer", drag)
    for invalid in ["unknown-pack", "race", "star"] {
        var missing = tap
        missing.expression = invalid
        panel.show(missing, fadeBubble: false)
        precondition(panel.person.visibleLook == puffer)
        panel.dismiss()
    }
    let expired = Line(
        id: "expired", type: "news", label: "", context: "", text: "", detail: "", url: nil, expires: 1,
        expression: "smile")
    panel.show(expired, fadeBubble: false)
    precondition(panel.person.visibleLook == puffer && panel.speech.isHidden)
    // Show actual stationary UI states together, using the same renderer as the app.
    func example(_ type: String, _ id: String, _ fallback: Line) -> Line {
        for _ in 0..<24 {
            if let line = library.pick("auto", type), line.id == id { return line }
        }
        return fallback
    }
    let messages = [
        (hoodie, tap), (Look(), example("quote", "quote/drink", quote)),
        (puffer, example("aside", "aside/calm", drag)),
    ]
    let group = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 810, height: 390), styleMask: .borderless, backing: .buffered,
        defer: false)
    let cards = group.contentView!
    for (index, pair) in messages.enumerated() {
        let origin = CGFloat(index) * 270
        let portrait = Portrait(frame: NSRect(x: origin + 14, y: 0, width: 242, height: 242))
        portrait.store = store
        portrait.look = pair.0
        portrait.messageExpression = pair.1.expression
        cards.addSubview(portrait)
        let bubble = Speech(frame: NSRect(x: origin + 2, y: 242, width: 266, height: 166))
        bubble.line = pair.1
        cards.addSubview(bubble)
    }
    save(cards, "pairings", scale: 1)
    save(cards, "pairings-hd")
    let room = FittingRoom(store, hoodie)
    save(room.contentView!, "fitting", scale: 1)
    save(room.contentView!, "fitting-hd")
    if let idx = CommandLine.arguments.firstIndex(of: "--packs") {
        let root = URL(fileURLWithPath: CommandLine.arguments[idx + 1])
        let extra = Wardrobe(local: root)
        precondition(extra.skipped.isEmpty && extra.items.count > store.items.count)
        let testRoom = FittingRoom(extra, Look())
        guard let card = testRoom.cards.first(where: { store.get($0.item.id) == nil }) else {
            fatalError("Missing sample")
        }
        card.performClick(nil)
        precondition(testRoom.look[card.item.kind] == card.item.id)
        save(testRoom.contentView!, "sample-pack", scale: 1)
        print("Wearing", card.item.id)
    }
    let testApp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let fm = FileManager.default
    defer { try? fm.removeItem(at: testApp) }
    let testPack = testApp.appendingPathComponent("example")
    try! fm.createDirectory(at: testPack, withIntermediateDirectories: true)
    let manifest = testPack.appendingPathComponent("pack.json")
    try! fm.copyItem(
        at: file("Packs/04-pins/wardrobe-v1.png"), to: testPack.appendingPathComponent("clip.png"))
    let pack =
        #"{"author":"Test","items":[{"id":"demo","kind":"pin","name":"Demo","image":"clip.png","crop":[0.5,0.5,0.5,0.5],"box":[0.33,0.05,0.14,0.09]}]}"#
    try! Data(pack.utf8).write(to: manifest)
    let custom = Wardrobe(local: testApp)
    precondition(custom.skipped.isEmpty && custom.get("demo")?.bitmap != nil)
    let trial = FittingRoom(custom, Look())
    trial.cards.first { $0.item.id == "demo" }!.performClick(nil)
    precondition(trial.look.pin == "demo")
    try! Data(pack.replacingOccurrences(of: "clip.png", with: "../clip.png").utf8).write(to: manifest)
    precondition(Wardrobe(local: testApp).skipped == ["example"])
    print("Verified custom pack and rejected invalid path")
    if CommandLine.arguments.contains("--live") {
        var complete = false
        library.refresh { complete = true }
        let end = Date().addingTimeInterval(26)
        while !complete && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        print(library.info, library.counts())
        precondition(complete && library.sourceCount == 3, "Live read failed")
        if let news = library.pick("click/tap", "news") {
            precondition(news.text.contains("我") && news.source != nil)
            sample(puffer, "news", news)
        }
    }
    precondition(!library.broken)
    panel.dismiss()
    precondition(panel.speech.isHidden)
    print("OK")
}
