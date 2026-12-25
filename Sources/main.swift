import AppKit

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let testing = CommandLine.arguments.contains("--smoke-test")
    private let domain = "io.github.znonymity.piasnews.desk.test." + UUID().uuidString
    private lazy var prefs: UserDefaults = testing ? UserDefaults(suiteName: domain)! : .standard
    private var status: NSStatusItem!
    private lazy var library = Library(useOverrides: !testing)
    private var panel: PetWindow!
    private lazy var store = Wardrobe(local: testing ? nil : userPacks)
    private var room: FittingRoom?
    private var pending = "tap"
    private var lastTap = Date.distantPast
    private var customNotice = ""

    private let sizes: [CGFloat] = [186, 242, 306]
    private let modes = ["all", "quote", "news", "aside"]

    private var index: Int { min(2, max(0, prefs.integer(forKey: "size"))) }
    private var mode: String { modes[min(3, max(0, prefs.integer(forKey: "mode")))] }
    func applicationDidFinishLaunching(_ note: Notification) {
        prefs.register(defaults: ["size": 1, "followsSpeech": true])
        panel = PetWindow(size: sizes[index])
        panel.person.toolTip = "81 Desk · 轻点看一句，按住拖动，点衣服打开试衣间"
        panel.person.store = store
        panel.person.look = savedLook()
        panel.fitting.run = { [weak self] in self?.openRoom() }
        panel.person.action = { [weak self] action in
            guard let self = self else { return }
            if action == "drag" {
                self.savePosition()
                self.pending = "drag"
                return
            }
            if Date().timeIntervalSince(self.lastTap) < 0.22 { return }
            self.lastTap = Date()
            self.speak()
        }
        panel.person.popup = { [weak self] event in
            guard let self = self else { return }
            let menu = NSMenu()
            self.fill(menu)
            NSMenu.popUpContextMenu(menu, with: event, for: self.panel.person)
        }
        panel.speech.clicked = { [weak self] in
            if let url = self?.panel.speech.line?.source {
                NSWorkspace.shared.open(url)
            } else {
                self?.panel.dismiss()
            }
        }
        if let pos = prefs.string(forKey: "point") {
            panel.setFrameOrigin(NSPointFromString(pos))
            panel.clampToScreen()
        } else {
            panel.clampToScreen(reset: true)
        }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "81"
        status.button?.font = NSFont.boldSystemFont(ofSize: 14)
        status.button?.toolTip = "81 Desk · Piasnews 车库"
        let m = NSMenu()
        m.delegate = self
        status.menu = m
        if testing {
            panel.alphaValue = 0
            panel.ignoresMouseEvents = true
        }
        panel.orderFrontRegardless()
        if testing {
            DispatchQueue.main.async { self.exerciseControls() }
            return
        }
        library.refresh()
        Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in self?.library.refresh()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(resume), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changeScreen),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }
    private func exerciseControls() {
        func command(_ code: String) {
            let menu = NSMenu()
            menuNeedsUpdate(menu)
            let items = menu.items.flatMap { $0.submenu?.items ?? [$0] }
            doIt(items.first { $0.representedObject as? String == code }!)
        }
        let bubble = panel.speech
        precondition(panel.isVisible && bubble.isHidden)
        precondition(panel.person.visibleLook.expression == "direct" && savedLook().followsSpeech)
        panel.person.action?("tap")
        precondition(panel.person.visibleLook.expression == "original")
        precondition(savedLook().expression == "direct")
        command("follow")
        precondition(!savedLook().followsSpeech && panel.person.visibleLook.expression == "direct")
        command("follow")
        precondition(savedLook().followsSpeech && panel.person.visibleLook.expression == "original")
        precondition(bubble.line?.type == "quote")
        precondition(bubble.detailsMenu()?.items.last?.representedObject as? URL == bubble.line?.source)
        precondition(bubble.detailsMenu()?.items.first?.title == bubble.line?.label)
        panel.person.action?("drag")
        precondition(bubble.line?.type == "quote" && prefs.string(forKey: "point") != nil)
        panel.contentView?.layoutSubtreeIfNeeded()
        let point = panel.contentView!.convert(NSPoint(x: 10, y: 10), from: bubble.closeButton)
        precondition(panel.contentView!.hitTest(point) === bubble.closeButton)
        bubble.closeButton.performClick(nil)
        precondition(bubble.isHidden && bubble.detailsMenu() == nil)
        command("next")
        precondition(bubble.line?.context == "挪位置" && panel.person.visibleLook.expression == "blank")
        bubble.closeButton.performClick(nil)
        precondition(panel.person.visibleLook.expression == "direct")
        panel.fitting.performClick(nil)
        let choice = room!.cards.first { $0.item.id == "smile" }!
        choice.performClick(nil)
        room!.link.performClick(nil)
        precondition(!room!.look.followsSpeech && savedLook().followsSpeech)
        precondition(room!.look.expression == "smile" && panel.person.look == Look())
        room!.cancel.performClick(nil)
        precondition(panel.person.look == Look() && !room!.isVisible)
        command("room")
        for id in ["blank", "puffer", "koala"] { room!.cards.first { $0.item.id == id }!.performClick(nil) }
        room!.link.performClick(nil)
        room!.save.performClick(nil)
        precondition(
            savedLook() == Look(expression: "blank", outfit: "puffer", pin: "koala", followsSpeech: false))
        precondition(panel.person.look == savedLook() && bubble.isHidden)
        command("next")
        precondition(bubble.line?.context == "换装" && panel.person.visibleLook == savedLook())
        command("follow")
        precondition(panel.person.visibleLook == Look(expression: "original", outfit: "puffer", pin: "koala"))
        command("room")
        precondition(room!.look == savedLook() && room!.look.expression == "blank")
        room!.cancel.performClick(nil)
        command("size.2")
        precondition(panel.person.frame.height == 306)
        command("mode.1")
        precondition(bubble.isHidden && bubble.detailsMenu() == nil)
        command("next")
        precondition(bubble.line?.type == "quote")
        command("mode.2")
        command("next")
        precondition(bubble.line?.id == "status")
        command("mode.3")
        command("next")
        precondition(bubble.line?.type == "aside")
        command("visible")
        precondition(!panel.isVisible && bubble.isHidden)
        command("visible")
        precondition(panel.isVisible && bubble.isHidden)
        command("mouse")
        precondition(!panel.ignoresMouseEvents)
        command("mouse")
        precondition(panel.ignoresMouseEvents)
        command("next")
        let shown = panel.person.visibleLook
        let id = bubble.line!.id
        let delay: TimeInterval = CommandLine.arguments.contains("--linger") ? 17 : 0.6
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            precondition(!bubble.isHidden && bubble.line?.id == id && bubble.alphaValue > 0.95)
            precondition(self.panel.person.visibleLook == shown)
            bubble.closeButton.performClick(nil)
            precondition(
                bubble.isHidden && bubble.line == nil && self.panel.person.visibleLook == self.savedLook())
            self.prefs.removePersistentDomain(forName: self.domain)
            self.panel.orderOut(nil)
            NSStatusBar.system.removeStatusItem(self.status)
            print(
                "OK: tap, match, pin, restore, close, no autoplay, drag, preview, cancel, dress, persist, resize, channels, visibility, click-through"
            )
            NSApp.terminate(nil)
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.orderFrontRegardless()
        panel.clampToScreen()
        return true
    }
    @objc func changeScreen() { panel.clampToScreen() }
    @objc func resume() {
        if let expiry = panel.speech.line?.expires, expiry <= Date().timeIntervalSince1970 * 1000 {
            panel.dismiss()
        }
        library.refresh()
    }
    private func savedLook() -> Look {
        var look = Look()
        // Migrate v1.0 index preferences to stable pack IDs without overwriting existing choices.
        look.outfit = ["race", "hoodie", "puffer"][min(2, max(0, prefs.integer(forKey: "outfit")))]
        look.pin = ["none", "star", "koala"][min(2, max(0, prefs.integer(forKey: "pin")))]
        for slot in Slot.allCases {
            if let id = prefs.string(forKey: "look." + slot.rawValue) { look[slot] = id }
        }
        look.followsSpeech = prefs.bool(forKey: "followsSpeech")
        return store.normalized(look)
    }
    func openRoom(_ initial: Look? = nil) {
        if !testing { NSApp.activate(ignoringOtherApps: true) }
        if let prior = room, prior.isVisible {
            prior.makeKeyAndOrderFront(nil)
            return
        }
        let window = FittingRoom(store, initial ?? panel.person.look)
        room = window
        window.commit = { [weak self] next in
            guard let self = self else { return }
            for slot in Slot.allCases { self.prefs.set(next[slot], forKey: "look." + slot.rawValue) }
            self.prefs.set(next.followsSpeech, forKey: "followsSpeech")
            self.panel.dismiss()
            self.panel.person.look = next
            self.pending = "dress"
        }
        window.folder.run = { [weak self] in self?.openPacks() }
        window.reload.run = { [weak self, weak window] in
            guard let self = self, let window = window else { return }
            let previous = Set(self.store.items.map { $0.id })
            let draft = window.look
            window.close()
            self.store = Wardrobe(local: self.testing ? nil : userPacks)
            self.panel.person.store = self.store
            self.panel.person.look = self.savedLook()
            self.openRoom(self.store.normalized(draft))
            if let added = self.room?.cards.first(where: { !previous.contains($0.item.id) }) {
                added.scrollToVisible(added.bounds)
            }
            if !self.store.skipped.isEmpty {
                let alert = NSAlert()
                alert.messageText = "部分素材没有载入"
                alert.informativeText = self.store.skipped.joined(separator: "、") + "。请检查图片、配置和重复的 ID。"
                alert.beginSheetModal(for: self.room!)
            }
        }
        if testing {
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderFrontRegardless()
        } else {
            window.makeKeyAndOrderFront(nil)
        }
    }
    private func openPacks() {
        do {
            try FileManager.default.createDirectory(at: userPacks, withIntermediateDirectories: true)
            NSWorkspace.shared.open(userPacks)
        } catch { NSApp.presentError(error) }
    }
    func savePosition() {
        panel.clampToScreen()
        prefs.set(NSStringFromPoint(panel.frame.origin), forKey: "point")
    }
    func speak() {
        guard panel.isVisible else { return }
        let row = library.pick("click/" + pending, mode)
        pending = "tap"
        if let row = row {
            panel.show(row)
        } else {
            let noNews = mode == "news"
            panel.show(
                Line(
                    id: "status", type: "news", label: "Piasnews", context: "",
                    text: noNews ? "暂时没有我的新动态。" : "暂无可用语料。", detail: library.info, url: nil, expires: nil))
        }
    }
    func menuNeedsUpdate(_ menu: NSMenu) { fill(menu) }
    func fill(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ command: String = "", parent: NSMenu? = nil, on: Bool = false)
            -> NSMenuItem
        {
            let i = NSMenuItem(
                title: title, action: command.isEmpty ? nil : #selector(doIt(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = command
            i.state = on ? .on : .off
            (parent ?? menu).addItem(i)
            return i
        }
        func group(_ name: String, _ key: String, _ values: [String]) {
            let child = NSMenu()
            add(name).submenu = child
            for (i, label) in values.enumerated() {
                _ = add(label, key + "." + String(i), parent: child, on: prefs.integer(forKey: key) == i)
            }
        }
        _ = add("81 Desk   ·   非官方 AI 形象")
        if panel.isVisible { _ = add(panel.speech.isHidden ? "说一句" : "换一句", "next") }
        if panel.isVisible, let details = panel.speech.detailsMenu() {
            add("关于这句话").submenu = details
        }
        _ = add("试衣间…", "room")
        _ = add(panel.isVisible ? "隐藏桌宠" : "显示桌宠", "visible")
        _ = add("鼠标穿透", "mouse", on: panel.ignoresMouseEvents)
        _ = add("回到屏幕右下角", "reset")
        menu.addItem(.separator())
        group("大小", "size", ["小", "中", "大"])
        menu.addItem(.separator())
        _ = add("表情跟随气泡", "follow", on: panel.person.look.followsSpeech)
        group("气泡内容", "mode", ["混合", "经典原话", "新闻和赛程", "原创冷幽默"])
        _ = add("贡献服装与发饰 ↗", "contribute")
        _ = add("打开本地语料库…", "edit")
        _ = add("重新读取语料", "reload")
        if !customNotice.isEmpty { _ = add(customNotice) }
        menu.addItem(.separator())
        _ = add(library.info)
        _ = add("刷新新闻和赛程", "refresh")
        _ = add("去 Piasnews ↗", "site")
        _ = add("退出 81 Desk", "quit")
    }
    @objc func doIt(_ item: NSMenuItem) {
        guard let value = item.representedObject as? String else { return }
        let fields = value.components(separatedBy: ".")
        if fields.count == 2, let n = Int(fields[1]) {
            let key = fields[0]
            prefs.set(n, forKey: key)
            switch key {
            case "size":
                panel.resize(sizes[index])
                savePosition()
                pending = "resize"
            case "mode":
                panel.dismiss()
                pending = "tap"
            default: break
            }
            return
        }
        switch value {
        case "visible":
            if panel.isVisible {
                panel.dismiss()
                panel.orderOut(nil)
            } else {
                panel.orderFrontRegardless()
                pending = "return"
            }
        case "next": speak()
        case "room": openRoom()
        case "follow":
            panel.person.look.followsSpeech.toggle()
            let enabled = panel.person.look.followsSpeech
            prefs.set(enabled, forKey: "followsSpeech")
            room?.setFollowsSpeech(enabled)
        case "contribute":
            NSWorkspace.shared.open(
                URL(string: "https://github.com/ZnonYmitY/81-desk/blob/main/CONTRIBUTING.md")!)
        case "mouse": panel.ignoresMouseEvents.toggle()
        case "reset":
            panel.ignoresMouseEvents = false
            panel.orderFrontRegardless()
            panel.clampToScreen(reset: true)
            savePosition()
            pending = "return"
        case "site": NSWorkspace.shared.open(URL(string: "https://znonymity.github.io/piasnews/")!)
        case "refresh": library.refresh()
        case "edit":
            do {
                try library.exportEditable()
                NSWorkspace.shared.open(dataFolder)
            } catch { customNotice = "无法打开语料目录" }
        case "reload":
            customNotice = library.reload() ? "已重新读取语料" : "有语料格式错误，已用内置版本"
            panel.dismiss()
        case "quit": NSApp.terminate(nil)
        default: break
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--verify") {
    verify()
} else {
    let delegate = App()
    app.delegate = delegate
    app.run()
}
