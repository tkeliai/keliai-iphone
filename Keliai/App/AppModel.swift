import Foundation
import KeliaiKit
import Observation
import UIKit

enum AppPhase: Equatable {
    case starting
    case unreachable(String)
    case login
    case waiting
    case updateRequired(URL?)
    case ready
}

enum AppTab: String {
    case people, works, more
}

/// Kuri programėlės dalis rodoma: sistema (Microsoft), kelionės lapas (SMS arba sistemos sesija) ar savitarna (SMS).
enum AppSpace: String {
    case system, lapas, mano
}

/// Programėlės būsena: serveris, sesija, naudotojas ir bendra lauko būsena (data, objektas) visiems skirtukams.
@MainActor
@Observable
final class AppModel {
    var server: ServerEnvironment = .current {
        didSet { ServerEnvironment.current = server }
    }

    var phase: AppPhase = .starting
    /// Atidaryta dalis; įsimenama (vairuotojas, prisijungęs SMS, kitą kartą iškart patenka į lapą).
    var space: AppSpace = AppSpace(rawValue: Prefs.string("app.space") ?? "") ?? .system {
        didSet { Prefs.set("app.space", space.rawValue) }
    }
    var mode: Mode?
    var me: Me?
    private(set) var token: String?

    var tab: AppTab = AppTab(rawValue: Prefs.string("m.last") ?? "") ?? .people {
        didSet { Prefs.set("m.last", tab.rawValue) }
    }

    /// „Pradžia" (plytelės) vietoj skirtukų. Pirmą kartą — pradžia.
    var showHome = Prefs.string("m.last") == nil

    /// Pasirinkta diena (paleidus — šiandien Vilniuje, neįsimenama).
    var date = LocalDate.today()
    var sites: [Site] = []
    var sitesError: String?
    /// Objektų sąrašas bent kartą įkeltas (iki tol — ne „objektų nėra“, o įkėlimas).
    var sitesLoaded = false
    var siteId: String? = Prefs.string("field.site") {
        didSet { Prefs.set("field.site", siteId) }
    }

    /// Palietus pranešimą: ekranas, kurį „Pradžia" turi atidaryti (paima ir išvalo `HomeView`).
    var pendingScreen: ModuleScreen?
    /// Palietus mašinos gedimo pranešimą: mašina, kurios kortelę turi atidaryti „Užsakymai".
    var pendingMachineId: String?

    /// Didinama po pakeitimų, kurie paliečia kitų ekranų duomenis.
    var revision = 0

    /// Paskutinė data, kai programėlė buvo aktyvi — grįžus kitą dieną data perstatoma į šiandien.
    private var activeDay = LocalDate.today()

    var api: APIClient {
        APIClient(baseURL: server.url, token: token, client: Self.clientHeader)
    }

    var site: Site? { sites.first { $0.id == siteId } }

    func has(_ feature: String) -> Bool { mode?.has(feature) ?? false }

    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }

    static var clientHeader: String { "ios/\(appVersion) (\(buildNumber))" }

    static var deviceName: String {
        "\(UIDevice.current.model) · iOS \(UIDevice.current.systemVersion)"
    }

    // MARK: - Paleidimas

    func start() async {
        phase = .starting
        Prefs.cleanHidden()
        ManoModel.clearFiles() // likę savitarnos PDF (jei programėlė buvo uždaryta su atidarytu dokumentu)
        token = Keychain.token(for: server)
        do {
            let mode: Mode = try await api.get("/api/auth/mode")
            self.mode = mode
            if let min = mode.clients?.ios?.minVersion, Self.isOlder(Self.appVersion, than: min) {
                phase = .updateRequired(mode.clients?.ios?.updateUrl.flatMap(URL.init(string:)))
                return
            }
        } catch {
            phase = .unreachable((error as? APIError)?.message ?? error.localizedDescription)
            return
        }
        guard token != nil else {
            phase = .login
            return
        }
        await loadMe()
    }

    /// Grįžus iš fono: šviežias `mode`, nauja diena — šiandien.
    func resume() async {
        let today = LocalDate.today()
        if today != activeDay {
            activeDay = today
            date = today
        }
        // Programėlė atidaryta — skaičius nuo piktogramos nuimamas.
        PushCenter.clearBadge()
        guard phase == .ready else { return }
        if let mode: Mode = try? await api.get("/api/auth/mode") { self.mode = mode }
        revision += 1
    }

    func loadMe() async {
        do {
            let me: Me = try await api.get("/api/auth/me")
            await signedIn(me)
        } catch let error as APIError where error.status == 401 {
            dropSession()
        } catch let error as APIError where error.status == 403 {
            phase = .waiting
        } catch {
            phase = .unreachable((error as? APIError)?.message ?? error.localizedDescription)
        }
    }

    private func signedIn(_ me: Me) async {
        self.me = me
        guard !me.roles.isEmpty else {
            phase = .waiting
            return
        }
        phase = .ready
        if let owner = PushCenter.owner(server: server, me: me) {
            let client = api
            Task { await PushCenter.shared.sync(api: client, owner: owner) }
        }
        await loadSites()
    }

    // MARK: - Pranešimai

    /// Paliestas pranešimas: atidaromas pranešimo ekranas (per sistemos „Pradžią").
    func open(_ route: PushRoute) {
        // Pranešimai — sistemos naudotojui. Be sistemos sesijos (vairuotojas ar savitarna, prisijungę
        // SMS) žmogus lieka savo dalyje, o ne metamas į Microsoft prisijungimą.
        guard token != nil else { return }
        if space != .system { space = .system }
        let target: ModuleScreen
        switch route {
        case .reminders:
            target = .reminders
        case .waybills:
            target = .waybills
        case let .machine(id):
            // Mašinos kortelė — „Užsakymuose" (technikos sąrašas).
            pendingMachineId = id
            target = .orders
        case .home:
            // Konkretaus ekrano nėra — kas atidaryta (forma), tas ir lieka.
            return
        }
        // „Pradžia" pati nusprendžia: tas pats ekranas jau atidarytas — neliečiamas.
        pendingScreen = target
        if !showHome { showHome = true }
    }

    func loadSites() async {
        do {
            let ws: Workspace = try await api.get("/api/workspace", query: ["month": date.monthString, "page": "1"])
            sites = ws.sites
            sitesError = nil
            sitesLoaded = true
            if siteId == nil || !ws.sites.contains(where: { $0.id == siteId }) {
                siteId = Rules.defaultSite(ws.sites)?.id
            }
        } catch {
            handle(error)
            sitesError = (error as? APIError)?.message ?? error.localizedDescription
        }
    }

    // MARK: - Prisijungimas

    func completeLogin(code: String, verifier: String) async throws {
        let session: NativeSession = try await api.send(
            "POST", "/api/auth/native/token",
            body: NativeTokenInput(code: code, verifier: verifier, device: Self.deviceName))
        try accept(session)
    }

    func demoLogin(persona: String) async throws {
        let session: NativeSession = try await api.send(
            "POST", "/api/auth/native/demo",
            body: NativeDemoInput(persona: persona, device: Self.deviceName))
        try accept(session)
    }

    private func accept(_ session: NativeSession) throws {
        try Keychain.save(token: session.token, for: server)
        token = session.token
        Task { await signedIn(session.me) }
    }

    func logout() async {
        if token != nil {
            // Pirma — įrenginio žetonas (kol sesija dar galioja), tada pati sesija.
            await PushCenter.shared.signOut(api: api)
            try? await api.run("POST", "/api/auth/logout")
        }
        dropSession()
    }

    /// 401 bet kur → žetonas ištrinamas, prisijungimo langas.
    func dropSession() {
        pendingScreen = nil
        pendingMachineId = nil
        PushCenter.shared.forgetLocal()
        Keychain.delete(for: server)
        token = nil
        me = nil
        sites = []
        sitesLoaded = false
        phase = .login
    }

    /// Bendra klaidų tvarka: 401 — atsijungti, 403 be rolių — laukti prieigos.
    func handle(_ error: Error) {
        guard let e = error as? APIError else { return }
        if e.status == 401 {
            dropSession()
        } else if e.status == 403 && phase == .ready {
            Task { await recheckAccess() }
        }
    }

    /// 403: jei rolės atimtos — „Laukiama prieigos“. Kitaip (nėra teisės tik šiam veiksmui) nieko nekeičia.
    private var recheckingAccess = false
    private func recheckAccess() async {
        guard !recheckingAccess else { return }
        recheckingAccess = true
        defer { recheckingAccess = false }
        guard let me: Me = try? await api.get("/api/auth/me") else { return }
        self.me = me
        if me.roles.isEmpty { phase = .waiting }
    }

    func switchServer(_ next: ServerEnvironment) async {
        guard next != server else { return }
        server = next
        me = nil
        sites = []
        sitesLoaded = false
        siteId = nil
        await start()
    }

    func changed() { revision += 1 }

    // MARK: - Versijos

    /// „1.2" < „1.10" — skaitiniai komponentai.
    static func isOlder(_ version: String, than other: String) -> Bool {
        let a = version.split(separator: ".").map { Int($0) ?? 0 }
        let b = other.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x < y }
        }
        return false
    }
}

/// `UserDefaults` — tik sąsajos nustatymai (docs/04 lentelė). Žetonas — Keychain.
enum Prefs {
    static func string(_ key: String) -> String? { UserDefaults.standard.string(forKey: key) }

    static func set(_ key: String, _ value: String?) {
        if let value { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
    }

    static func bool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) == nil ? value : UserDefaults.standard.bool(forKey: key)
    }

    static func set(_ key: String, _ value: Bool) { UserDefaults.standard.set(value, forKey: key) }

    /// Paslėpti žmonės / mašinos dienai (`field.hidden.<siteId>.<date>`).
    static func hidden(_ key: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    static func setHidden(_ key: String, _ ids: Set<String>) {
        UserDefaults.standard.set(Array(ids).sorted(), forKey: key)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: key + ".at")
    }

    /// Senesni nei 30 d. paslėpimai išvalomi.
    static func cleanHidden() {
        let limit = Date().timeIntervalSince1970 - 30 * 86400
        for (key, value) in UserDefaults.standard.dictionaryRepresentation()
        where key.hasSuffix(".at") && (key.hasPrefix("field.hidden.") || key.hasPrefix("machine.hidden.")) {
            if let at = value as? Double, at < limit {
                UserDefaults.standard.removeObject(forKey: String(key.dropLast(3)))
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }
}
