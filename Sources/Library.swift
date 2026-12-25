import Foundation
import JavaScriptCore

struct Line: Codable {
    let id, type, label, context, text, detail: String
    let url: String?
    let expires: Double?
    var expression: String?
    var source: URL? { url.flatMap(validURL) }
}

func validURL(_ s: String) -> URL? {
    guard let u = URL(string: s), u.scheme == "https", u.host != nil, u.user == nil, u.password == nil else {
        return nil
    }
    return u
}
let resources = Bundle.main.resourceURL!
func file(_ name: String) -> URL { resources.appendingPathComponent(name) }
let dataFolder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Piasnews Desk", isDirectory: true)

final class Library {
    private let js = JSContext()!
    private let feeds = ["hot-events", "session-results", "calendar"]
    private let names = ["quotes", "asides", "news"]
    private let session: URLSession
    private var busy = false
    private(set) var info = "尚未连接"
    private(set) var broken = false
    private(set) var sourceCount = 0

    init(useOverrides: Bool = true) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 24
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        session = URLSession(configuration: config)
        js.exceptionHandler = { [weak self] _, e in
            self?.broken = true
            NSLog("Desk feed error %@", e?.toString() ?? "unknown")
        }
        let checker: @convention(block) (String) -> Bool = { validURL($0) != nil }
        js.setObject(checker, forKeyedSubscript: "nativeSafeLink" as NSString)
        // Evaluate only bundled code. Both downloaded data and user entries are parsed as JSON.
        let core = try! String(contentsOf: file("rotation.js"), encoding: .utf8)
        js.evaluateScript(
            core + """

                const feed = {};
                const state = rotation();
                function put(name, data, defaults) {
                  const value = JSON.parse(data);
                  feed[name] = defaults ? withExpressionDefaults(value,JSON.parse(defaults)) : value;
                }
                function currentLines(now) {
                  return withFreshLines(evergreen(feed.quotes,feed.asides),
                    [...raceLines(feed.calendar,feed["session-results"],now),
                     ...freshNews(feed["hot-events"],feed.news,now)]);
                }
                function pick(action, mode, now, h) {
                  const all = currentLines(now).filter(l => mode === "all" || mode === l.type);
                  return JSON.stringify(action.startsWith("click/") ? state.request(all, now, action.slice(6), h) : state.next(all,now,action,h));
                }
                function counts(now) {
                  return JSON.stringify(currentLines(now).reduce((o,x)=>{o[x.type]=(o[x.type]||0)+1; return o},{}));
                }
                """)
        _ = reload(useOverrides: useOverrides)
    }

    @discardableResult func load(_ name: String, _ bytes: Data, defaults: String = "") -> Bool {
        guard bytes.count < 3_000_000, let json = try? JSONSerialization.jsonObject(with: bytes),
            let text = String(data: bytes, encoding: .utf8)
        else { return false }
        if names.contains(name) {
            guard let rows = json as? [[String: Any]],
                rows.allSatisfy({ row in
                    guard let id = row["id"] as? String, !id.isEmpty else { return false }
                    if name != "asides" {
                        guard let url = row["url"] as? String, validURL(url) != nil else { return false }
                    }
                    if name == "news" {
                        return row["itemId"] is String && row["fact"] is String && row["source"] is String
                    }
                    guard row["en"] is String && row["zh"] is String else { return false }
                    if name == "quotes" { return row["context"] is String }
                    if row["context"] != nil && !(row["context"] is String) { return false }
                    if row["trigger"] != nil
                        && !["tap", "drag", "resize", "return", "dress"].contains(
                            row["trigger"] as? String ?? "")
                    {
                        return false
                    }
                    if row["hours"] != nil {
                        guard let hours = row["hours"] as? [Int], hours.count == 2,
                            (0..<24).contains(hours[0]), (0...24).contains(hours[1]),
                            hours[0] != hours[1]
                        else { return false }
                    }
                    return true
                }), Set(rows.compactMap { $0["id"] as? String }).count == rows.count
            else { return false }
        } else {
            guard let dict = json as? [String: Any], dict["generated_at"] is String else { return false }
            if name == "calendar" && !(dict["races"] is [Any]) { return false }
            if name == "hot-events" && !(dict["events"] is [Any]) { return false }
            if name == "session-results" && !(dict["result_available"] is Bool) { return false }
        }
        js.objectForKeyedSubscript("put").call(withArguments: [name, text, defaults])
        return true
    }

    func reload(useOverrides: Bool = true) -> Bool {
        var clean = true
        for n in names {
            let f = n + ".json"
            guard let bundled = try? Data(contentsOf: file(f)) else {
                clean = false
                continue
            }
            if useOverrides, let data = try? Data(contentsOf: dataFolder.appendingPathComponent(f)) {
                if load(n, data, defaults: String(decoding: bundled, as: UTF8.self)) { continue }
                clean = false
            }
            if !load(n, bundled) { clean = false }
        }
        return clean
    }
    func exportEditable() throws {
        try FileManager.default.createDirectory(at: dataFolder, withIntermediateDirectories: true)
        for name in names + ["README"] {
            let f = name == "README" ? "README.txt" : name + ".json"
            let url = dataFolder.appendingPathComponent(f)
            if !FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.copyItem(at: file(f), to: url)
            }
        }
    }
    func pick(_ action: String = "auto", _ mode: String = "all", date: Date = Date()) -> Line? {
        let args: [Any] = [
            action, mode, date.timeIntervalSince1970 * 1000, Calendar.current.component(.hour, from: date),
        ]
        guard let raw = js.objectForKeyedSubscript("pick")?.call(withArguments: args)?.toString() else {
            return nil
        }
        return try? JSONDecoder().decode(Line.self, from: Data(raw.utf8))
    }
    func counts() -> String {
        js.objectForKeyedSubscript("counts")?.call(withArguments: [Date().timeIntervalSince1970 * 1000])?
            .toString() ?? ""
    }
    func refresh(done: (() -> Void)? = nil) {
        guard !busy else { return }
        busy = true
        info = "正在更新 Piasnews…"
        sourceCount = 0
        let group = DispatchGroup()
        for name in feeds {
            group.enter()
            let endpoint = URL(string: "https://znonymity.github.io/piasnews/data/" + name + ".json")!
            session.dataTask(with: endpoint) { [weak self] data, response, _ in
                DispatchQueue.main.async {
                    defer { group.leave() }
                    if let self = self, let d = data, (response as? HTTPURLResponse)?.statusCode == 200,
                        self.load(name, d)
                    {
                        self.sourceCount += 1
                    }
                }
            }.resume()
        }
        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            self.busy = false
            let clock = DateFormatter()
            clock.dateFormat = "HH:mm"
            self.info =
                self.sourceCount == 0
                ? "离线 · 暂无新数据" : "Piasnews " + String(self.sourceCount) + "/3 · " + clock.string(from: Date())
            done?()
        }
    }
}
