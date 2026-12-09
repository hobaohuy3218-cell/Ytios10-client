import Foundation

/// Gọi REST API của Invidious, tự đổi sang instance dự phòng khi lỗi mạng / timeout / HTTP lỗi / JSON lỗi.
final class InvidiousAPI {
    static let shared = InvidiousAPI()

    /// Danh sách dự phòng. Instance công cộng thay đổi theo thời gian: kiểm tra danh sách mới tại https://api.invidious.io
    /// hoặc nhập instance riêng trong Bạn → Cài đặt.
    static let defaultInstances: [String] = [
        "https://yewtu.be",
        "https://inv.nadeko.net",
        "https://invidious.nerdvpn.de",
        "https://invidious.privacyredirect.com",
        "https://iv.melmac.space",
        "https://invidious.fdn.fr",
        "https://yt.artemislena.eu",
        "https://inv.tux.pizza"
    ]

    static func normalize(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "" }
        if !t.contains("://") { t = "https://" + t }
        while t.hasSuffix("/") { t.removeLast() }
        return t
    }

    /// Thứ tự thử: instance tự nhập → instance chạy tốt gần nhất → danh sách mặc định.
    var candidates: [String] {
        var list = [String]()
        func add(_ s: String) {
            let n = InvidiousAPI.normalize(s)
            if !n.isEmpty && !list.contains(n) { list.append(n) }
        }
        add(AppSettings.shared.customInstance)
        add(AppSettings.shared.lastWorkingInstance)
        for s in InvidiousAPI.defaultInstances { add(s) }
        return list
    }

    // MARK: Request có failover

    /// completion luôn chạy trên main thread. json == nil nghĩa là mọi instance đều lỗi.
    func get(_ path: String, query: [String: String] = [:], completion: @escaping (Any?, String) -> Void) {
        attempt(candidates, 0, path, query, completion)
    }

    private func attempt(_ list: [String], _ index: Int, _ path: String, _ query: [String: String],
                         _ completion: @escaping (Any?, String) -> Void) {
        guard index < list.count else {
            DispatchQueue.main.async { completion(nil, "") }
            return
        }
        let base = list[index]
        guard var comps = URLComponents(string: base) else {
            attempt(list, index + 1, path, query, completion)
            return
        }
        comps.path = comps.path + path
        comps.queryItems = query.keys.sorted().map { URLQueryItem(name: $0, value: query[$0]) }
        guard let url = comps.url else {
            attempt(list, index + 1, path, query, completion)
            return
        }

        HTTPClient.shared.apiSession.dataTask(with: url) { [weak self] data, response, error in
            var json: Any?
            if error == nil, let http = response as? HTTPURLResponse, http.statusCode == 200, let data = data {
                json = try? JSONSerialization.jsonObject(with: data, options: [])
            }
            // Instance báo lỗi dạng {"error": "..."} → coi như thất bại và thử instance khác
            if let d = json as? [String: Any], d["error"] != nil, d["videoId"] == nil {
                json = nil
            }
            if let json = json {
                AppSettings.shared.lastWorkingInstance = base
                DispatchQueue.main.async { completion(json, base) }
            } else if let self = self {
                self.attempt(list, index + 1, path, query, completion)
            } else {
                DispatchQueue.main.async { completion(nil, "") }
            }
        }.resume()
    }

    // MARK: Endpoint

    func trending(type: String?, completion: @escaping ([Video]?) -> Void) {
        var q = ["region": AppSettings.shared.region]
        if let t = type { q["type"] = t }
        get("/api/v1/trending", query: q) { json, base in
            completion(InvidiousAPI.videos(from: json, base: base))
        }
    }

    func search(_ text: String, extra: [String: String] = [:], page: Int = 1,
                completion: @escaping ([Video]?) -> Void) {
        var q = extra
        q["q"] = text
        q["type"] = "video"
        q["page"] = String(page)
        q["region"] = AppSettings.shared.region
        get("/api/v1/search", query: q) { json, base in
            completion(InvidiousAPI.videos(from: json, base: base))
        }
    }

    func details(id: String, completion: @escaping (VideoDetails?) -> Void) {
        var q = [String: String]()
        if AppSettings.shared.useProxy { q["local"] = "true" }
        get("/api/v1/videos/" + id, query: q) { json, base in
            if let d = json as? [String: Any] {
                completion(VideoDetails(json: d, base: base))
            } else {
                completion(nil)
            }
        }
    }

    private static func videos(from json: Any?, base: String) -> [Video]? {
        guard let arr = json as? [[String: Any]] else { return nil }
        return arr.compactMap { Video(json: $0, base: base) }
    }
}
