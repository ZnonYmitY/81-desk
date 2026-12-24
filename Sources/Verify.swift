import AppKit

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
    func save(_ view: NSView, _ name: String, scale: CGFloat = 2) {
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
        try! bytes.write(to: out.appendingPathComponent(name + ".png"))
    }
    let hoodie = Look(expression: "smile", outfit: "hoodie", pin: "koala")
    let puffer = Look(expression: "blank", outfit: "puffer", pin: "star")
    save(panel.contentView!, "idle")
    func sample(_ look: Look, _ name: String, _ line: Line) {
        panel.person.look = look
        panel.speech.line = line
        panel.speech.isHidden = false
        save(panel.contentView!, name)
        print(name, line.label, line.text)
    }
    sample(Look(), "race", library.pick()!)
    sample(hoodie, "hoodie", library.pick("tap")!)
    sample(puffer, "puffer", library.pick("drag")!)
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
