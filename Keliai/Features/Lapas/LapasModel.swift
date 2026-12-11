import CoreLocation
import Foundation
import KeliaiKit
import Observation

enum LapasPhase: Equatable {
    case loading
    case login
    case failed(String)
    case updateRequired
    case ready
}

/// „Kelionės lapo" sesija: SMS (slapukas `dsid` iš Keychain) arba sistemos naudotojo (`X-Keliai-Session`).
/// Šios dvi tapatybės niekada nesiunčiamos kartu.
@MainActor
@Observable
final class LapasSession {
    let app: AppModel
    var phase: LapasPhase = .loading
    var me: DriverMe?
    /// Darbinis klientas — su `X-Keliai-Staff` ir `X-Keliai-Actor` (tik šio žmogaus vardu).
    private(set) var api: APIClient?
    /// Atidaryta su sistemos sesija (ne SMS): atsijungimo čia nėra — grįžtama į „Keliai".
    private(set) var system = false
    var loginError = ""
    var logoutError = ""
    /// Įspėjimas virš lapo (pvz. nepavyko įsiminti prisijungimo telefone).
    var warning = ""
    /// Didinama, kai grįžus iš fono Vilniuje jau kita diena — lapas pereina į „šiandien".
    private(set) var dayRevision = 0
    @ObservationIgnored private var activeDay = LocalDate.today()
    @ObservationIgnored private var checkingSystem = false
    /// Didinama po kiekvieno veiksmo — ekranai perskaito duomenis iš naujo.
    var revision = 0

    init(app: AppModel) {
        self.app = app
    }

    var staff: Bool { me?.isStaff ?? false }
    var ivazEnabled: Bool { app.has("ivaz") }
    var feedbackEnabled: Bool { app.has("feedback") }
    /// Kol serverio režimas nežinomas — neblokuojama (serveris pats atmes).
    var enabled: Bool { app.mode == nil || app.has("drivers") }
    var canUseSystem: Bool { app.token != nil }

    private func base(_ credential: Credential) -> APIClient {
        APIClient(baseURL: app.server.url, credential: credential,
                  headers: ["X-Keliai-Lapas": DriverRules.lapasVersion], client: AppModel.clientHeader)
    }

    func changed() { revision += 1 }

    /// Programėlė grįžo iš fono: duomenys perskaitomi; jei prasidėjo kita diena — rodoma šiandien.
    func resumed() {
        let today = LocalDate.today()
        if today != activeDay {
            activeDay = today
            dayRevision += 1
        }
        changed()
    }

    /// `/me` per senai lapo versijai atsako 401 (ne 409). Darbo užklausa versiją tikrina dar prieš sesiją:
    /// 409 su kodu — reikia atnaujinti programėlę, 401 — sesijos tikrai nebėra; `nil` — nepavyko sužinoti.
    private func outdated(_ client: APIClient) async -> Bool? {
        do {
            try await client.run("GET", "/api/driver/machines")
            return false
        } catch {
            guard let e = error as? APIError else { return nil }
            if DriverRules.isUpdateRequired(e) { return true }
            return e.status == 401 ? false : nil
        }
    }

    /// Ar sistemos (Microsoft) sesija dar galioja: `false` — tikrai ne (401), `nil` — nepavyko sužinoti.
    private func systemAlive() async -> Bool? {
        do {
            try await app.api.run("GET", "/api/auth/me")
            return true
        } catch {
            guard let e = error as? APIError else { return nil }
            if e.status == 401 { return false }
            // 403 (laukiama prieigos) — sesija yra; kita (ryšys, 5xx) — nežinoma.
            return e.status == 403 ? true : nil
        }
    }

    /// Paleidus: paskutinis naudotas būdas, jei jo sesija dar yra.
    func start() async {
        phase = .loading
        if Prefs.string("lapas.mode") == "staff", app.token != nil {
            await openSystem()
        } else if let token = Keychain.token(for: app.server, .lapas) {
            await openSms(token)
        } else {
            phase = .login
        }
    }

    private func openSms(_ token: String) async {
        let probe = base(.cookie(name: "dsid", value: token))
        do {
            let me: DriverMe = try await probe.get("/api/driver/me")
            ready(me, probe.adding(headers: ["X-Keliai-Staff": "0", "X-Keliai-Actor": me.actorId]), system: false)
        } catch {
            let e = error as? APIError
            if e?.status == 401 {
                // 401 gali reikšti ir per seną versiją — tada žetonas neištrinamas.
                switch await outdated(probe) {
                case .some(true):
                    phase = .updateRequired
                case .some(false):
                    Keychain.delete(for: app.server, .lapas)
                    phase = .login
                case .none:
                    phase = .failed("Nepavyko pasiekti serverio.")
                }
            } else if let e, Self.isUpdateRequired(e) {
                phase = .updateRequired
            } else {
                phase = .failed("Nepavyko pasiekti serverio.")
            }
        }
    }

    /// Kelionės lapas prisijungusio sistemos naudotojo vardu (darbų vadovas, vadovas).
    func openSystem() async {
        guard let token = app.token else {
            phase = .login
            return
        }
        phase = .loading
        loginError = ""
        let session = base(.session(token))
        do {
            let me: DriverMe = try await session
                .adding(headers: ["X-Keliai-Staff": "1", "X-Keliai-Lapas-Screen": "system"])
                .get("/api/driver/me")
            ready(me, session.adding(headers: ["X-Keliai-Staff": "1", "X-Keliai-Actor": me.actorId]), system: true)
        } catch {
            let e = error as? APIError
            if e?.status == 401 {
                // 401 čia — ne vien pasibaigusi sesija (per sena versija, neleista rolė): sistemos sesija
                // naikinama tik tada, kai ir `/api/auth/me` atsako 401.
                if await outdated(session) == true {
                    phase = .updateRequired
                } else if await systemAlive() == false {
                    app.dropSession()
                    app.space = .system
                } else {
                    loginError = "Nepavyko atidaryti kelionės lapų."
                    phase = .login
                }
            } else if let e, Self.isUpdateRequired(e) {
                phase = .updateRequired
            } else {
                loginError = e.map { $0.status > 0 ? $0.message : "Nepavyko atidaryti kelionės lapų." }
                    ?? "Nepavyko atidaryti kelionės lapų."
                phase = .login
            }
        }
    }

    private func ready(_ me: DriverMe, _ api: APIClient, system: Bool) {
        self.me = me
        self.api = api
        self.system = system
        loginError = ""
        logoutError = ""
        warning = ""
        Prefs.set("lapas.mode", system ? "staff" : "sms")
        phase = .ready
    }

    func requestCode(phone: String) async throws -> DriverCodeSent {
        try await base(.none).send("POST", "/api/driver/auth/code", body: DriverCodeInput(phone: phone))
    }

    /// SMS kodo patikra: slapukas `dsid` — į Keychain.
    func verify(phone: String, code: String) async throws {
        // Jei telefone dar yra senas `dsid` — siunčiamas kartu (kaip naršyklė): serveris jį panaikina.
        let old = Keychain.token(for: app.server, .lapas)
        let client = old.map { base(.cookie(name: "dsid", value: $0)) } ?? base(.none)
        let result: (DriverMe, String?) = try await client.sendCapturing(
            "POST", "/api/driver/auth/verify", body: DriverVerifyInput(phone: phone, code: code), cookie: "dsid")
        guard let token = result.1 else {
            throw APIError(status: -1, message: "Nepavyko prisijungti. Bandykite dar kartą.")
        }
        var saved = true
        do {
            try Keychain.save(token: token, for: app.server, .lapas)
        } catch {
            saved = false
            // Senasis žetonas serveryje jau panaikintas — telefone jo nebelaikome.
            Keychain.delete(for: app.server, .lapas)
        }
        let me = result.0
        let api = base(.cookie(name: "dsid", value: token))
            .adding(headers: ["X-Keliai-Staff": "0", "X-Keliai-Actor": me.actorId])
        ready(me, api, system: false)
        if !saved {
            warning = "Prisijungimo nepavyko įsiminti telefone — paleidus programėlę iš naujo reikės prisijungti dar kartą."
        }
    }

    /// Atsijungimas (tik SMS sesijai).
    func logout() async {
        guard let api, !system else { return }
        logoutError = ""
        do {
            try await api.run("POST", "/api/driver/auth/logout")
        } catch {
            if (error as? APIError)?.status != 401 {
                logoutError = "Nepavyko atsijungti. Bandykite dar kartą."
                return
            }
        }
        dropSms()
    }

    private func dropSms() {
        Keychain.delete(for: app.server, .lapas)
        me = nil
        api = nil
        phase = .login
    }

    /// Grįžti į pagrindinę programėlę.
    func leave() {
        app.space = .system
    }

    /// Iš lapo į prisijungimo langą (pvz. pasirinkti kitą būdą) — sesijos nenaikinamos.
    func toLogin() {
        me = nil
        api = nil
        phase = .login
    }

    /// Užklausos klaidos tekstas ekranui; kartu sutvarko 401 / „atnaujinkite".
    func message(_ error: Error) -> String {
        handle(error)
        return (error as? APIError)?.message ?? APIError.generic
    }

    /// Kaip veb: pagal klaidos kodą `LAPAS_UPDATE_REQUIRED`, ne pagal tekstą.
    static func isUpdateRequired(_ e: APIError) -> Bool {
        DriverRules.isUpdateRequired(e)
    }

    /// 401 dirbant sistemos sesija: jei pati sistemos sesija dar galioja — tik grįžtama į lapo prisijungimą.
    private func systemRejected() async {
        let alive = await systemAlive()
        guard system, phase == .ready else { return }
        if alive == false {
            app.dropSession()
            app.space = .system
        } else if alive == true {
            me = nil
            api = nil
            loginError = "Kelionės lapo sesija nebegalioja. Atidarykite lapą iš naujo."
            phase = .login
        }
    }

    /// Bendra klaidų tvarka: 401 — sesija baigėsi; 409 su „atnaujinkite" — per sena programėlė.
    func handle(_ error: Error) {
        guard let e = error as? APIError else { return }
        if e.status == 401 {
            if system {
                guard !checkingSystem else { return }
                checkingSystem = true
                Task { @MainActor in
                    await self.systemRejected()
                    self.checkingSystem = false
                }
            } else {
                dropSms()
            }
        } else if Self.isUpdateRequired(e) {
            phase = .updateRequired
        }
    }
}

/// Vieno veiksmo būsena (`useCommand`): užimta, klaida, pranešimas.
@MainActor
@Observable
final class LapasCommand {
    let session: LapasSession
    var busy = false
    var error: String?
    var notice: String?

    init(session: LapasSession) {
        self.session = session
    }

    func clearError() { error = nil }

    /// Įvykdo veiksmą; nepavykus — `nil` ir klaidos tekstas. Po bet kurios baigties duomenys perskaitomi.
    @discardableResult
    func run<T>(_ done: String? = nil, _ work: () async throws -> T) async -> T? {
        guard !busy else { return nil }
        busy = true
        error = nil
        notice = nil
        defer { busy = false }
        do {
            let result = try await work()
            notice = done
            session.changed()
            return result
        } catch {
            session.handle(error)
            self.error = (error as? APIError)?.message ?? APIError.generic
            session.changed()
            return nil
        }
    }
}

/// Operacijos raktas: tas pats, kol veiksmo baigtis neaiški (pakartojus serveris įrašo tik kartą).
@MainActor
final class LapasOp {
    var id = UUID().uuidString.lowercased()
    var sig = ""
    var scope = ""
    var unknown = false

    func renew() {
        id = UUID().uuidString.lowercased()
        sig = ""
        scope = ""
        unknown = false
    }
}

struct LapasPosition: Equatable, Sendable {
    let lat: Double
    let lng: Double
    let accuracy: Double
}

/// Vienkartinis telefono vietos nustatymas (tik paspaudus veiksmą — nuolat nesekama).
@MainActor
final class LapasLocator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<LapasPosition?, Never>] = []
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    private func allowed(_ status: CLAuthorizationStatus) -> Bool {
        status == .authorizedWhenInUse || status == .authorizedAlways
    }

    func locate(timeout seconds: Double = 10) async -> LapasPosition? {
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted { return nil }
        return await withCheckedContinuation { (continuation: CheckedContinuation<LapasPosition?, Never>) in
            waiters.append(continuation)
            guard waiters.count == 1 else { return }
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
            timeout = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                if Task.isCancelled { return }
                self?.finish(nil)
            }
        }
    }

    private func finish(_ position: LapasPosition?) {
        timeout?.cancel()
        timeout = nil
        let list = waiters
        waiters = []
        for continuation in list { continuation.resume(returning: position) }
    }

    private func authorizationChanged() {
        guard !waiters.isEmpty else { return }
        let status = manager.authorizationStatus
        if allowed(status) {
            manager.requestLocation()
        } else if status != .notDetermined {
            finish(nil)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizationChanged() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let position = LapasPosition(lat: (last.coordinate.latitude * 1_000_000).rounded() / 1_000_000,
                                     lng: (last.coordinate.longitude * 1_000_000).rounded() / 1_000_000,
                                     accuracy: max(0, last.horizontalAccuracy).rounded())
        Task { @MainActor in self.finish(position) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}

/// Telefono vieta atidarius veiksmo langą ir artimiausi objektai (`usePosition`, `useNear`).
@MainActor
@Observable
final class LapasPositionModel {
    var pos: LapasPosition?
    var locating = false
    var near: DriverNear?
    @ObservationIgnored private let locator = LapasLocator()
    @ObservationIgnored private var started = false

    /// Pradeda ieškoti vietos; radus — paklausia serverio artimiausių objektų.
    func start(api: APIClient?, machineId: String) {
        guard !started else { return }
        started = true
        locating = true
        let locator = self.locator
        let task = Task { @MainActor in await locator.locate() }
        Task { @MainActor in
            let p = await task.value
            self.pos = p
            self.locating = false
            guard let p, let api else { return }
            // Koordinatės — užklausos kūne (ne adrese).
            self.near = try? await api.send("POST", "/api/driver/near",
                                            body: DriverNearInput(machineId: machineId, lat: p.lat, lng: p.lng),
                                            as: DriverNear.self)
        }
    }

    /// Vieta siuntimui: jei telefonas dar ieško — palaukiama trumpai (ne ilgiau 2,5 s).
    func settle() async -> LapasPosition? {
        var waited = 0
        while pos == nil, locating, waited < 25 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            waited += 1
        }
        return pos
    }

    func note(manual: Bool) -> String {
        if manual { return "Laikas nurodytas ranka — vieta neįrašoma." }
        if let pos { return "Vieta užfiksuota (±\(Int(pos.accuracy)) m)." }
        return locating ? "Nustatoma vieta…" : "Vieta neužfiksuota (telefone neleista) — įrašas bus be jos."
    }
}
