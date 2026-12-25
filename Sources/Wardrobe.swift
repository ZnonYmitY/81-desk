import AppKit
import ImageIO

enum Slot: String, Codable, CaseIterable {
    case expression, outfit, pin
    var label: String {
        switch self {
        case .expression: return "表情"
        case .outfit: return "服装"
        case .pin: return "发饰"
        }
    }
}
struct Look: Equatable {
    var expression = "direct"
    var outfit = "race"
    var pin = "none"
    var followsSpeech = true
    subscript(slot: Slot) -> String {
        get {
            switch slot {
            case .expression: return expression
            case .outfit: return outfit
            case .pin: return pin
            }
        }
        set {
            switch slot {
            case .expression: expression = newValue
            case .outfit: outfit = newValue
            case .pin: pin = newValue
            }
        }
    }
}

struct Pack: Decodable {
    let author: String
    let items: [Item]
}
struct Item: Decodable {
    let id, name: String
    let kind: Slot
    var image: String?
    var crop, box: [CGFloat]?
    var angle: CGFloat?
    var faceMask: Bool?
    var mouthMask: Bool?
    var eyeMask: Bool?
    var overlay: Bool?
    var artist = ""
    var bitmap: NSImage?
    enum CodingKeys: String, CodingKey {
        case id, name, kind, image, crop, box, angle, faceMask, mouthMask, eyeMask, overlay
    }
    // Contributor coordinates use a top-left origin. AppKit drawing uses the bottom-left.
    func region(_ coords: [CGFloat]?, in rect: NSRect) -> NSRect {
        guard let a = coords else { return rect }
        return NSRect(
            x: rect.minX + a[0] * rect.width, y: rect.maxY - (a[1] + a[3]) * rect.height,
            width: a[2] * rect.width, height: a[3] * rect.height)
    }
    func draw(_ bounds: NSRect, sample: Bool = false) {
        guard let bitmap = bitmap else { return }
        let source = region(crop, in: NSRect(origin: .zero, size: bitmap.size))
        var target = region(box, in: bounds)
        if sample {
            let scale = min(bounds.width / source.width, bounds.height / source.height)
            let w = source.width * scale
            let h = source.height * scale
            target = NSRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.interpolationQuality = .high
        ctx.translateBy(x: target.midX, y: target.midY)
        ctx.rotate(by: (angle ?? 0) * .pi / 180)
        let r = NSRect(
            x: -target.width / 2, y: -target.height / 2, width: target.width, height: target.height)
        let mask = (mouthMask == true || faceMask == true || eyeMask == true) && kind == .expression
        if mask { ctx.beginTransparencyLayer(auxiliaryInfo: nil) }
        bitmap.draw(in: r, from: source, operation: .sourceOver, fraction: 1)
        if mask {
            // Optional soft edge for aligned full portrait expression artwork.
            ctx.saveGState()
            ctx.setBlendMode(.destinationIn)
            if eyeMask == true {
                // Eye strip for a registered portrait. Preserve the brows and lower face.
                ctx.translateBy(x: 0.006 * bounds.width, y: 0.267 * bounds.height)
                ctx.scaleBy(x: 0.102 * bounds.width, y: 0.019 * bounds.height)
            } else if mouthMask == true {
                // Local expression art starts below the eyes, 25.5% down the portrait.
                // Draw from the original outfit above this region for every expression.
                ctx.translateBy(x: 0.008 * bounds.width, y: 0.163 * bounds.height)
                ctx.scaleBy(x: 0.107 * bounds.width, y: 0.082 * bounds.height)
            } else {
                ctx.translateBy(x: 0.006 * bounds.width, y: 0.24 * bounds.height)
                ctx.scaleBy(x: 0.12 * bounds.width, y: 0.144 * bounds.height)
            }
            let gradient = CGGradient(
                colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: [1, 1, 1, 1, 1, 0],
                locations: [0, 0.74, 1], count: 3)!
            ctx.drawRadialGradient(
                gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1,
                options: .drawsAfterEndLocation)
            ctx.restoreGState()
            ctx.endTransparencyLayer()
        }
    }
}
let userPacks = dataFolder.appendingPathComponent("Packs", isDirectory: true)
final class Wardrobe {
    private(set) var items = [
        Item(id: "none", name: "不佩戴", kind: .pin)
    ]
    private(set) var skipped = [String]()
    private let fm = FileManager.default
    private var cache = [URL: NSImage]()
    private var pixels = 0
    private enum Problem: Error { case invalid }
    init(local: URL? = userPacks) {
        read(file("Packs"))
        if let root = local { read(root) }
    }
    func choices(_ kind: Slot) -> [Item] { items.filter { $0.kind == kind } }
    func get(_ id: String) -> Item? { items.first { $0.id == id } }
    func normalized(_ input: Look) -> Look {
        var result = input
        for slot in Slot.allCases where get(input[slot])?.kind != slot { result[slot] = Look()[slot] }
        return result
    }
    func draw(_ look: Look, in rect: NSRect) {
        if get(look.outfit)?.overlay == true { get("race")?.draw(rect) }
        get(look.outfit)?.draw(rect)
        let face = get(look.expression)
        if face?.eyeMask == true { get("original")?.draw(rect) }
        face?.draw(rect)
        get(look.pin)?.draw(rect)
    }
    private func regular(_ url: URL, cap: Int) throws -> Data {
        let attr = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
        guard attr.isRegularFile == true, attr.isSymbolicLink != true, (attr.fileSize ?? 0) <= cap else {
            throw Problem.invalid
        }
        return try Data(contentsOf: url)
    }
    private func bitmap(_ url: URL) throws -> NSImage {
        if let image = cache[url] { return image }
        let bytes = try regular(url, cap: 8 * 1024 * 1024)
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
            CGImageSourceGetType(source) as String? == "public.png", CGImageSourceGetCount(source) == 1,
            let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let w = info[kCGImagePropertyPixelWidth] as? Int,
            let h = info[kCGImagePropertyPixelHeight] as? Int,
            (1...3072).contains(w), (1...3072).contains(h), pixels + w * h <= 80_000_000,
            let cg = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw Problem.invalid }
        let image = NSImage(cgImage: cg, size: NSSize(width: w, height: h))
        pixels += w * h
        cache[url] = image
        return image
    }
    private func valid(_ box: [CGFloat]?) -> Bool {
        guard let a = box else { return true }
        return a.count == 4 && a.allSatisfy { $0 >= 0 && $0 <= 1 } && a[2] > 0 && a[3] > 0
            && a[0] + a[2] <= 1.00001 && a[1] + a[3] <= 1.00001
    }
    private func read(_ root: URL) {
        guard
            let dirs = try? fm.contentsOfDirectory(
                at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        else { return }
        for dir in dirs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            do {
                let attr = try dir.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard attr.isDirectory == true, attr.isSymbolicLink != true else { throw Problem.invalid }
                let pack = try JSONDecoder().decode(
                    Pack.self, from: regular(dir.appendingPathComponent("pack.json"), cap: 65536))
                guard (1...60).contains(pack.author.count), (1...32).contains(pack.items.count),
                    items.count + pack.items.count <= 256
                else { throw Problem.invalid }
                var next = [Item]()
                for var item in pack.items {
                    guard item.id.range(of: "^[a-z0-9][a-z0-9_-]{0,47}$", options: .regularExpression) != nil,
                        (1...16).contains(item.name.count), get(item.id) == nil,
                        !next.contains(where: { $0.id == item.id }),
                        let image = item.image,
                        image.range(of: "^[a-zA-Z0-9_-]+[.]png$", options: .regularExpression) != nil,
                        item.mouthMask != true || (item.faceMask != true && item.kind == .expression),
                        item.eyeMask != true
                            || (item.faceMask != true && item.mouthMask != true && item.kind == .expression),
                        valid(item.box), valid(item.crop), abs(item.angle ?? 0) <= 180
                    else { throw Problem.invalid }
                    item.bitmap = try bitmap(dir.appendingPathComponent(image))
                    item.artist = pack.author
                    next.append(item)
                }
                items.append(contentsOf: next)
            } catch { skipped.append(dir.lastPathComponent) }
        }
    }
}
