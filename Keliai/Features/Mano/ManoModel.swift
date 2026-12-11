import Foundation
import KeliaiKit
import Observation

/// Savitarnos skiltys (kaip veb `tabs.ts`).
enum ManoTab: String, CaseIterable, Identifiable {
    case home, leave, documents, familiarizations, hours, profile, security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Pradžia"
        case .leave: return "Atostogos"
        case .documents: return "Dokumentai"
        case .familiarizations: return "Susipažinimai"
        case .hours: return "Valandos"
        case .profile: return "Profilis"
        case .security: return "Saugumas"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .leave: return "calendar"
        case .documents: return "doc.text"
        case .familiarizations: return "doc.badge.ellipsis"
        case .hours: return "clock"
        case .profile: return "person"
        case .security: return "checkmark.shield"
        }
    }

    /// Ar skiltis žmogui rodoma (modulis jo įmonėje).
    func shown(_ me: ManoMe) -> Bool {
        switch self {
        case .documents: return me.sections.documents
        // v109: ir įmonės dokumentai susipažinti (patvirtinimas SMS kodu).
        case .familiarizations: return me.sections.familiarizations || me.sections.acks
        case .hours: return me.sections.timesheet
        default: return true
        }
    }
}

/// Savitarnos „Mano“ būsena: SMS sesija (`msid` — tik Keychain), prisijungęs žmogus, atidaryta skiltis.
/// Kiekviena `/api/self` užklausa — su antrašte `X-Keliai-Self: 1` ir be sistemos sesijos antraštės.
@MainActor
@Observable
final class ManoModel {
    enum Phase: Equatable {
        case loading
        case failed(String)
        case login
        case ready
    }

    var phase: Phase = .loading
    var me: ManoMe?
    var tab: ManoTab = .home
    /// Didinama „patraukus žemyn“ — skiltys persikrauna.
    var revision = 0
    /// Baigėsi jau atidarytas kabinetas — prisijungimo ekrane pasakoma kodėl.
    var ended = false
    /// „Atjungti visus įrenginius“ neįvyko (šio įrenginio sesija jau buvo pasibaigusi) — reikia pakartoti.
    /// Atskirai kiekvienam serveriui (įkeliama `start`).
    var logoutAllPending = false {
        didSet { Prefs.set("mano.logoutAllPending.\(server.host)", logoutAllPending) }
    }
    /// Atidarytas dokumentas (Quick Look) — neveikimo riba kabineto nuo jo neuždaro.
    var previewing = false

    @ObservationIgnored private var server: ServerEnvironment = .current
    @ObservationIgnored private var token: String?
    @ObservationIgnored private var idle = ManoIdleClock()

    static let cookieName = "msid"
    private static let expiredText = "Prisijungimas baigėsi."

    private var api: APIClient {
        let credential: Credential
        if let token {
            credential = .cookie(name: Self.cookieName, value: token)
        } else {
            credential = .none
        }
        return APIClient(baseURL: server.url, credential: credential, headers: ["X-Keliai-Self": "1"],
                         client: AppModel.clientHeader)
    }

    static func text(_ error: Error) -> String {
        (error as? APIError)?.message ?? error.localizedDescription
    }

    // MARK: - Paleidimas

    func start(server: ServerEnvironment) async {
        self.server = server
        logoutAllPending = Prefs.bool("mano.logoutAllPending.\(server.host)", default: false)
        phase = .loading
        me = nil
        ended = false
        idle.stop()
        Self.clearFiles()
        token = Keychain.token(for: server, .mano)
        guard token != nil else {
            phase = .login
            return
        }
        do {
            let me: ManoMe = try await api.get("/api/self/me")
            opened(me)
        } catch let error as APIError where error.status == 401 {
            // Pirmas 401 neprisijungus — ne „baigėsi“.
            close()
        } catch {
            phase = .failed(Self.text(error))
        }
    }

    private func opened(_ me: ManoMe) {
        self.me = me
        idle.start(minutes: me.idleMinutes ?? 0)
        ended = false
        // „Atjungti visus“ neįvyko — pirmiausia ten, kur jį galima pakartoti.
        tab = logoutAllPending ? .security : .home
        phase = .ready
    }

    /// Sesijos nebėra: žetonas ištrinamas, rodomas prisijungimas.
    private func close() {
        Keychain.delete(for: server, .mano)
        token = nil
        me = nil
        idle.stop()
        Self.clearFiles()
        phase = .login
    }

    /// 401 arba neveikimo riba: kabinetas uždaromas. `used` — žetonas, su kuriuo siųsta užklausa (pavėlavęs
    /// senos sesijos atsakymas naujo prisijungimo neuždaro).
    private func expire(used: String?) {
        guard token != nil, used == token else { return }
        close()
        ended = true
    }

    /// Grįžus iš fono ar praėjus laikui: ekrane neturi likti duomenų po neveikimo ribos.
    func checkIdle() {
        if phase == .ready, !previewing, idle.over() { expire(used: token) }
    }

    func refresh() { revision += 1 }

    // MARK: - Užklausos

    /// Prieš užklausą: pasibaigusio prisijungimo pirma užklausa neturi atgaivinti.
    private func begin() throws -> String? {
        if idle.over() {
            expire(used: token)
            throw APIError(status: 401, message: Self.expiredText)
        }
        return token
    }

    private func finish(_ error: Error, used: String?) {
        guard let e = error as? APIError else { return }
        // Neveikimo laikas atnaujinamas tik po sėkmingo atsakymo (403/429/5xx sesijos serveryje nepratęsia).
        if e.status == 401 { expire(used: used) }
    }

    func get<T: Decodable & Sendable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        let used = try begin()
        do {
            let value: T = try await api.get(path, query: query)
            idle.touch()
            return value
        } catch {
            finish(error, used: used)
            throw error
        }
    }

    func send<T: Decodable & Sendable>(_ path: String, body: some Encodable & Sendable) async throws -> T {
        let used = try begin()
        do {
            let value: T = try await api.send("POST", path, body: body)
            idle.touch()
            return value
        } catch {
            finish(error, used: used)
            throw error
        }
    }

    // MARK: - Prisijungimas SMS kodu

    func requestCode(phone: String) async throws -> ManoCodeSent {
        try await api.send("POST", "/api/self/auth/code", body: ManoCodeInput(phone: phone))
    }

    /// Kodo patikra: serveris nustato slapuką `msid` — jis įrašomas į Keychain.
    func verify(phone: String, code: String) async throws {
        let result = try await api.sendCapturing("POST", "/api/self/auth/verify",
                                                 body: ManoVerifyInput(phone: phone, code: code),
                                                 cookie: Self.cookieName, as: ManoMe.self)
        guard let value = result.1 else { throw APIError(status: -1, message: APIError.generic) }
        do {
            try Keychain.save(token: value, for: server, .mano)
        } catch {
            // Sesija serveryje sukurta, bet neišsaugota — uždaroma, kad neliktų „pakibusios“.
            try? await api.with(credential: .cookie(name: Self.cookieName, value: value)).run("POST", "/api/self/auth/logout")
            throw error
        }
        token = value
        opened(result.0)
    }

    // MARK: - Atsijungimas

    /// Kabinetas uždaromas tik serveriui patvirtinus (arba kai sesijos jau nėra — 401). Nepavykus (ryšys, 5xx)
    /// lieka atidarytas — grąžinamas klaidos tekstas. „Atjungti visus“ su 401 — ne sėkmė: kiti įrenginiai liko
    /// prisijungę, todėl lieka nurodymas pakartoti.
    func signOut(all: Bool) async -> String? {
        if all, idle.over() {
            logoutAllPending = true
            close()
            return nil
        }
        do {
            try await api.run("POST", all ? "/api/self/sessions/logout-all" : "/api/self/auth/logout")
            if all { logoutAllPending = false }
        } catch let error as APIError where error.status == 401 {
            if all { logoutAllPending = true }
        } catch {
            return "Nepavyko atsijungti — patikrinkite ryšį ir bandykite dar kartą."
        }
        close()
        ended = false
        return nil
    }

    // MARK: - Dokumento PDF

    private static var filesFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("mano-dokumentai", isDirectory: true)
    }

    /// Laikinos dokumentų kopijos telefone nepaliekamos.
    static func clearFiles() {
        try? FileManager.default.removeItem(at: filesFolder)
    }

    /// PDF parsisiunčiamas su savitarnos sesija (kitaip serveris atmeta) ir padedamas į laikiną failą peržiūrai.
    /// Pirmas atsisiuntimas serveryje pažymi „atidarytas“.
    func pdf(_ ack: ManoAck) async throws -> URL {
        let used = try begin()
        var request = api.request("GET", "/api/self/acks/\(ack.id)/file")
        request.setValue("application/pdf", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 120
        let data: Data
        do {
            data = try await api.perform(request)
            idle.touch()
        } catch {
            finish(error, used: used)
            let status = (error as? APIError)?.status ?? 0
            throw APIError(status: status,
                           message: status == 404 ? "Dokumentas nerastas." : "Nepavyko atidaryti dokumento.")
        }
        do {
            let folder = Self.filesFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(ack.safeFileName)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            throw APIError(status: -1, message: "Nepavyko atidaryti dokumento.")
        }
    }

    /// Uždarius peržiūrą laikinas failas ištrinamas.
    func discard(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
