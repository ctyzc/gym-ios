import Foundation
import Observation
import Security

/// Синхронизация через секретный GitHub Gist — тот же файл и тот же алгоритм, что на сайте.
@MainActor
@Observable
final class GistSync {
    static let file = "workout-tracker-backup.json"
    private let store: Store
    private(set) var connected: Bool
    private(set) var busy = false
    private(set) var error: String?
    private(set) var syncedAt: Date?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored var onMerged: (() -> Void)?

    init(store: Store) {
        self.store = store
        connected = Keychain.get("gist-token") != nil
        if let t = UserDefaults.standard.object(forKey: "gist-synced") as? Date { syncedAt = t }
    }

    private var token: String? { Keychain.get("gist-token") }
    private var gistId: String? {
        get { UserDefaults.standard.string(forKey: "gist-id") }
        set { UserDefaults.standard.set(newValue, forKey: "gist-id") }
    }

    struct HTTPError: Error { let status: Int }

    private func request(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        var r = URLRequest(url: URL(string: "https://api.github.com" + path)!, cachePolicy: .reloadIgnoringLocalCacheData)
        r.httpMethod = method
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("Bearer \(token ?? "")", forHTTPHeaderField: "Authorization")
        if let body { r.httpBody = body; r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, resp) = try await URLSession.shared.data(for: r)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw HTTPError(status: status) }
        return data
    }

    private func text(for error: Error) -> String {
        switch (error as? HTTPError)?.status {
        case 401: "Токен не подходит или истёк"
        case 403: "У токена нет доступа к Gist"
        case let s?: "Ошибка GitHub \(s)"
        case nil: "Нет сети — синхронизирую позже"
        }
    }

    private struct GistFile: Decodable { let content: String?; let truncated: Bool?; let raw_url: String? }
    private struct Gist: Decodable { let id: String; let files: [String: GistFile] }

    private func fetchRemote() async throws -> SyncPayload? {
        guard let id = gistId else { return nil }
        let g = try JSON.decoder.decode(Gist.self, from: try await request("/gists/\(id)"))
        guard let f = g.files[Self.file] else { return nil }
        var raw = Data((f.content ?? "").utf8)
        if f.truncated == true, let u = f.raw_url, let url = URL(string: u) {
            raw = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)).0
        }
        return try? JSON.decoder.decode(SyncPayload.self, from: raw)
    }

    func connect(token: String) async {
        guard !token.isEmpty else { return }
        Keychain.set("gist-token", token)
        busy = true
        do {
            let list = try JSON.decoder.decode([Gist].self, from: try await request("/gists?per_page=100"))
            gistId = list.first { $0.files[Self.file] != nil }?.id
            connected = true
            busy = false
            await sync(manual: true)
        } catch {
            Keychain.delete("gist-token")
            self.error = text(for: error)
            busy = false
        }
    }

    func disconnect() {
        Keychain.delete("gist-token")
        gistId = nil
        connected = false
        error = nil
    }

    /// Изменения уходят с задержкой, чтобы несколько правок ушли одним запросом.
    func queue() {
        guard connected else { return }
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    func sync(manual: Bool = false) async {
        guard connected else { return }
        if busy { again = true; return }
        busy = true
        defer {
            busy = false
            if again { again = false; Task { await sync() } }
        }
        do {
            var remote: SyncPayload?
            do { remote = try await fetchRemote() } catch let e as HTTPError where e.status == 404 { gistId = nil }
            let merged = remote.map { r in store.applyRemote { $0.merge(remote: r) } } ?? false
            if merged { store.data.pruneDrafts(); store.save(); onMerged?() }
            let local = store.data.payload
            let same = remote.map { r in
                var r = r; r.savedAt = nil
                return (try? JSON.encoder.encode(r)) == (try? JSON.encoder.encode(local))
            } ?? false
            if !same {
                var out = local
                out.savedAt = ISO.string()
                let content = String(data: try JSON.encoder.encode(out), encoding: .utf8) ?? ""
                let body = try JSONSerialization.data(withJSONObject: [
                    "description": "Gym tracker sync", "public": false,
                    "files": [Self.file: ["content": content]],
                ])
                if let id = gistId {
                    _ = try await request("/gists/\(id)", method: "PATCH", body: body)
                } else {
                    let g = try JSON.decoder.decode(Gist.self, from: try await request("/gists", method: "POST", body: body))
                    gistId = g.id
                }
            }
            error = nil
            syncedAt = Date()
            UserDefaults.standard.set(syncedAt, forKey: "gist-synced")
            store.data.lastBackup = nowMs()
            store.save()
        } catch {
            self.error = text(for: error)
        }
    }
}

enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.ctyzc.gym", kSecAttrAccount as String: key]
    }
    static func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func set(_ key: String, _ value: String) {
        delete(key)
        var q = query(key)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
    static func delete(_ key: String) { SecItemDelete(query(key) as CFDictionary) }
}
