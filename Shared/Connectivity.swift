import Foundation
import WatchConnectivity

/// Снимок с iPhone для часов: программа, недавняя история, настройки и текущие тренировки.
struct Snapshot: Codable, Sendable {
    var program: Program
    var sessions: [Session]
    var settings: SharedSettings
    var draft: [String: Draft]
    var finishedAt: [String: Millis]
    var deleted: [String: Millis]
}

/// Связь iPhone ↔ часы (WatchConnectivity).
/// iPhone хранит историю и программу и шлёт часам снимок. Текущая тренировка общая: каждое
/// изменение уходит на другое устройство и сливается там по времени изменения.
@MainActor
final class Link: NSObject {
    static let shared = Link()
    private weak var store: Store?
    /// Вызывается, когда пришли данные с другого устройства и что-то изменилось.
    var onRemote: ((Change) -> Void)?
    private(set) var reachable = false

    func activate(_ store: Store) {
        self.store = store
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private var session: WCSession? {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return nil }
        #if os(iOS)
        guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return nil }
        #endif
        return WCSession.default
    }

    // MARK: отправка

    func sendDraft(_ dayId: String) {
        guard let store, let s = session else { return }
        var msg: [String: Any] = ["t": "draft", "day": dayId]
        if let d = store.data.draft[dayId] {
            guard let raw = try? JSON.encoder.encode(d) else { return }
            msg["d"] = raw
        } else {
            // тренировку завершили или сбросили — сообщаем явно, иначе другое устройство продолжит её
            msg["fin"] = String(store.data.finishedAt[dayId] ?? nowMs())
        }
        if s.isReachable { s.sendMessage(msg, replyHandler: nil, errorHandler: nil) }
        queueDrafts()
        #if os(iOS)
        sendSnapshot()
        #endif
    }

    /// Запасной путь, если другое устройство сейчас недоступно: последнее состояние всех черновиков.
    private func queueDrafts() {
        #if os(watchOS)
        guard let store, let s = session, let raw = try? JSON.encoder.encode(store.data.draft),
              let fins = try? JSON.encoder.encode(store.data.finishedAt) else { return }
        // тренировки, завершённые на часах за последние сутки, — на случай, если очередь не дошла
        let recent = store.data.sessions.filter { ($0.updatedAt ?? 0) > nowMs() - 86_400_000 }
        let sess = (try? JSON.encoder.encode(recent)) ?? Data()
        try? s.updateApplicationContext(["drafts": raw, "fins": fins, "sess": sess, "at": nowMs()])
        #endif
    }

    /// Тренировка, завершённая на часах: доставка гарантирована, даже если телефон далеко.
    func sendSession(_ session: Session) {
        guard let s = self.session, let raw = try? JSON.encoder.encode(session) else { return }
        // три пути, повторы отбрасываются по id: сразу, гарантированная очередь и общий контекст
        if s.isReachable { s.sendMessage(["t": "session", "s": raw], replyHandler: nil, errorHandler: nil) }
        s.transferUserInfo(["t": "session", "s": raw])
        queueDrafts()
    }

    #if os(iOS)
    func sendSnapshot() {
        guard let store, let s = session else { return }
        let d = store.data
        let snap = Snapshot(program: d.program, sessions: Array(d.sessions.prefix(40)), settings: d.settings,
                            draft: d.draft, finishedAt: d.finishedAt, deleted: d.deleted)
        guard let raw = try? JSON.encoder.encode(snap) else { return }
        try? s.updateApplicationContext(["snap": raw, "at": nowMs()])
        if s.isReachable { s.sendMessage(["t": "snap", "snap": raw], replyHandler: nil, errorHandler: nil) }
    }
    #endif

    // MARK: приём

    fileprivate func receive(_ msg: [String: Any]) {
        guard let store else { return }
        if let fin = (msg["fin"] as? String).flatMap({ Millis($0) }), let day = msg["day"] as? String {
            if store.applyRemote({ $0.endDraft(day, at: fin) }) {
                onRemote?(.draft(day))
                #if os(iOS)
                sendSnapshot()
                #endif
            }
        }
        if let raw = msg["sess"] as? Data, let list = try? JSON.decoder.decode([Session].self, from: raw) {
            var added = false
            for x in list where store.applyRemote({ $0.insertSession(x) }) { added = true }
            if added {
                onRemote?(.sessions)
                #if os(iOS)
                sendSnapshot()
                #endif
            }
        }
        if let raw = msg["fins"] as? Data, let fins = try? JSON.decoder.decode([String: Millis].self, from: raw) {
            for (day, t) in fins where store.applyRemote({ $0.endDraft(day, at: t) }) { onRemote?(.draft(day)) }
        }
        if let raw = msg["d"] as? Data, let day = msg["day"] as? String, let d = try? JSON.decoder.decode(Draft.self, from: raw) {
            if store.applyRemote({ $0.mergeDraft(day, d) }) {
                onRemote?(.draft(day))
                #if os(iOS)
                sendSnapshot()
                #endif
            }
        }
        if let raw = msg["drafts"] as? Data, let all = try? JSON.decoder.decode([String: Draft].self, from: raw) {
            var changed: [String] = []
            for (day, d) in all where store.applyRemote({ $0.mergeDraft(day, d) }) { changed.append(day) }
            for day in changed { onRemote?(.draft(day)) }
        }
        if let raw = msg["s"] as? Data, let s = try? JSON.decoder.decode(Session.self, from: raw) {
            if store.applyRemote({ $0.insertSession(s) }) {
                onRemote?(.sessions)
                onRemote?(.draft(s.dayId))
                #if os(iOS)
                sendSnapshot()
                #endif
            }
        }
        #if os(watchOS)
        if let raw = msg["snap"] as? Data, let snap = try? JSON.decoder.decode(Snapshot.self, from: raw) {
            let changed = store.applyRemote { d in
                let before = try? JSON.encoder.encode(d.payload)
                d.program = snap.program
                d.settings = snap.settings
                d.deleted = snap.deleted
                // свои незавершённые на телефоне тренировки не теряем
                let pending = d.sessions.filter { s in !snap.sessions.contains { $0.id == s.id } && snap.deleted[s.id] == nil && (s.updatedAt ?? 0) > nowMs() - 86_400_000 }
                d.sessions = (snap.sessions + pending).sorted { $0.date > $1.date }
                var draftChanged = false
                for (day, t) in snap.finishedAt where d.endDraft(day, at: t) { draftChanged = true }
                for (day, dr) in snap.draft where d.mergeDraft(day, dr) { draftChanged = true }
                return draftChanged || (try? JSON.encoder.encode(d.payload)) != before
            }
            if changed { onRemote?(.sessions) }
        }
        #endif
    }
}

extension Link: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext
        let raw = ctx.compactMapValues { $0 as? Data }
        let reachable = session.isReachable
        Task { @MainActor in
            self.reachable = reachable
            if !raw.isEmpty { self.receive(raw) }
            #if os(iOS)
            self.sendSnapshot()
            #else
            self.queueDrafts()   // при каждом запуске часов — их тренировки и состояние на телефон
            #endif
        }
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let r = session.isReachable
        Task { @MainActor in
            self.reachable = r
            #if os(iOS)
            if r { self.sendSnapshot() }
            #endif
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let raw = message.compactMapValues { v -> Any? in v is Data || v is String ? v : nil }
        nonisolated(unsafe) let m = raw
        Task { @MainActor in self.receive(m) }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        nonisolated(unsafe) let m = ctx
        Task { @MainActor in self.receive(m) }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo info: [String: Any]) {
        nonisolated(unsafe) let m = info
        Task { @MainActor in self.receive(m) }
    }
    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.sendSnapshot() }
    }
    #endif
}
