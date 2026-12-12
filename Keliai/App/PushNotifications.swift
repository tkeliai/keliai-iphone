import Foundation
import KeliaiKit
import Observation
import UIKit
import UserNotifications

/// Pranešimų į telefoną (APNs) klaidos — tekstai rodomi „Priminimų" ekrane.
enum PushError: Error {
    /// Žmogus neleido pranešimų (arba jie išjungti telefono nustatymuose).
    case denied
    /// iOS neatsakė į registraciją.
    case timeout
    /// Programėlė surinkta be pranešimų teisės (`aps-environment`).
    case unavailable
    case registration(String)

    var text: String {
        switch self {
        case .denied:
            "Pranešimai šiai programėlei telefone išjungti. Įjunkite: Nustatymai → Pranešimai → Keliai."
        case .timeout:
            "Telefonas neatsakė — bandykite dar kartą."
        case .unavailable:
            "Šioje programėlės versijoje pranešimai į telefoną dar neįjungti."
        case let .registration(message):
            "Nepavyko užregistruoti telefono pranešimams: \(message)"
        }
    }
}

/// Pranešimai į telefoną: įrenginio žetonas iš iOS, jo registracija serveryje ir paliesto pranešimo adresas.
@MainActor
@Observable
final class PushCenter {
    static let shared = PushCenter()

    /// Paliesto pranešimo adresas (veb kelias) — laukia, kol programėlė jį atidarys.
    var opened: String?
    /// Didinamas kiekvienu palietimu: tas pats adresas antrą kartą irgi atidaromas.
    var openedCount = 0

    @ObservationIgnored private var waiters: [UUID: CheckedContinuation<String, Error>] = [:]
    /// Kada paskutinį kartą registracija pakartota iš „Priminimų" (ne dažniau kaip kas 5 min.).
    @ObservationIgnored private var refreshedAt: Date?

    private static let ownerKey = "push.owner"
    private static let tokenKey = "push.token"

    /// APNs aplinka: iš Xcode — bandomoji, TestFlight ir App Store — tikroji.
    static var environment: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }

    /// Kieno pranešimai įjungti šiame telefone: serveris + naudotojas.
    static func owner(server: ServerEnvironment, me: Me?) -> String? {
        guard let me else { return nil }
        return "\(server.url.absoluteString)|\(me.id)"
    }

    func isOn(for owner: String?) -> Bool {
        guard let owner else { return false }
        return Prefs.string(Self.ownerKey) == owner && Prefs.string(Self.tokenKey) != nil
    }

    /// Ar šis telefonas tikrai gauna pranešimus: įjungta šiam žmogui ir leidimas telefone tebegalioja
    /// (jį galima atimti telefono nustatymuose).
    func status(for owner: String?) async -> Bool {
        guard isOn(for: owner) else { return false }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized && isOn(for: owner)
    }

    /// Atidarius „Priminimus": serveris pasako tik įrenginių skaičių (ne ar tarp jų šis telefonas), todėl
    /// registracija pakartojama — jei serveris įrenginį pašalino, jis grįžta.
    func refresh(api: APIClient, owner: String) async {
        if let at = refreshedAt, Date().timeIntervalSince(at) < 300 { return }
        refreshedAt = Date()
        await sync(api: api, owner: owner)
    }

    /// Nuima skaičių nuo programėlės piktogramos.
    static func clearBadge() {
        UNUserNotificationCenter.current().setBadgeCount(0, withCompletionHandler: nil)
    }

    // MARK: - Įjungimas ir išjungimas

    /// Leidimas → žetonas iš iOS → registracija serveryje.
    func enable(api: APIClient, owner: String) async throws {
        let granted = try await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .badge, .sound])
        guard granted else { throw PushError.denied }
        let token = try await deviceToken()
        let input = ApnsRegisterInput(token: token, environment: Self.environment)
        _ = try await api.send("POST", "/api/reminders/push/apns", body: input, as: PushDevices.self)
        Prefs.set(Self.ownerKey, owner)
        Prefs.set(Self.tokenKey, token)
    }

    func disable(api: APIClient) async throws {
        if let token = Prefs.string(Self.tokenKey) {
            let input = ApnsRemoveInput(token: token)
            _ = try await api.send("POST", "/api/reminders/push/apns/remove", body: input, as: PushDevices.self)
        }
        forgetLocal()
    }

    /// Atsijungiant: serveriui — kiek pavyks (be ryšio lieka tik vietinis išjungimas).
    func signOut(api: APIClient) async {
        guard let token = Prefs.string(Self.tokenKey) else { return }
        try? await api.run("POST", "/api/reminders/push/apns/remove", body: ApnsRemoveInput(token: token))
        forgetLocal()
    }

    /// Telefonas pranešimų nebegauna, kol kas nors vėl neįjungs.
    func forgetLocal() {
        guard Prefs.string(Self.ownerKey) != nil || Prefs.string(Self.tokenKey) != nil else { return }
        UserDefaults.standard.removeObject(forKey: Self.ownerKey)
        UserDefaults.standard.removeObject(forKey: Self.tokenKey)
        refreshedAt = nil
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    /// Prisijungus: jei pranešimai buvo įjungti šiam žmogui — žetonas atnaujinamas serveryje (jis gali
    /// pasikeisti); jei kitam — telefone išjungiami, kad svetimi priminimai neateitų.
    /// Po kiekvieno laukimo tikrinama, ar savininkas tebėra tas pats: per tą laiką žmogus galėjo
    /// atsijungti (ar pranešimus išjungti) — tada nieko neberegistruojama ir neįrašoma.
    func sync(api: APIClient, owner: String) async {
        guard let saved = Prefs.string(Self.ownerKey) else { return }
        guard saved == owner else {
            forgetLocal()
            return
        }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard Prefs.string(Self.ownerKey) == owner else { return }
        guard settings.authorizationStatus == .authorized else { return }
        guard let token = try? await deviceToken() else { return }
        guard Prefs.string(Self.ownerKey) == owner else { return }
        let input = ApnsRegisterInput(token: token, environment: Self.environment)
        let result = try? await api.send("POST", "/api/reminders/push/apns", body: input, as: PushDevices.self)
        guard Prefs.string(Self.ownerKey) == owner else {
            // Atsijungta, kol vyko registracija: ką tik įrašytas žetonas serveryje pašalinamas (kiek pavyks —
            // su sesija serveris jį pašalina ir pats).
            if result != nil {
                try? await api.run("POST", "/api/reminders/push/apns/remove", body: ApnsRemoveInput(token: token))
            }
            return
        }
        if result != nil { Prefs.set(Self.tokenKey, token) }
    }

    // MARK: - Žetonas iš iOS

    /// Paprašo iOS žetono ir laukia `AppDelegate` atsakymo (iki 15 s).
    private func deviceToken() async throws -> String {
        let id = UUID()
        return try await withCheckedThrowingContinuation { continuation in
            waiters[id] = continuation
            UIApplication.shared.registerForRemoteNotifications()
            Task {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                self.expire(id)
            }
        }
    }

    private func expire(_ id: UUID) {
        guard let waiter = waiters.removeValue(forKey: id) else { return }
        waiter.resume(throwing: PushError.timeout)
    }

    /// `didRegisterForRemoteNotificationsWithDeviceToken`.
    func registered(_ token: String) {
        let all = waiters
        waiters = [:]
        for waiter in all.values { waiter.resume(returning: token) }
    }

    /// `didFailToRegisterForRemoteNotificationsWithError`.
    func failed(_ error: PushError) {
        let all = waiters
        waiters = [:]
        for waiter in all.values { waiter.resume(throwing: error) }
    }

    // MARK: - Paliestas pranešimas

    func open(_ url: String?) {
        opened = url ?? "/"
        openedCount += 1
    }

    /// Paima laukiantį adresą (vieną kartą).
    func takeOpened() -> PushRoute? {
        guard let url = opened else { return nil }
        opened = nil
        return PushRoute.parse(url)
    }
}

/// iOS įvykiai, kurių SwiftUI neperduoda: įrenginio žetonas ir pranešimų rodymas / palietimas.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = ApnsToken.hex(deviceToken)
        Task { @MainActor in PushCenter.shared.registered(token) }
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // 3000 — programėlė pasirašyta be `aps-environment` (pranešimų teisė dar nepridėta).
        let ns = error as NSError
        let missing = ns.domain == NSCocoaErrorDomain && ns.code == 3000
        let message = error.localizedDescription
        Task { @MainActor in
            PushCenter.shared.failed(missing ? PushError.unavailable : PushError.registration(message))
        }
    }

    /// Programėlė atidaryta — pranešimas vis tiek parodomas juosta.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler:
                                            @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound, .badge])
    }

    /// Pranešimas paliestas — `url` iš serverio (`PushPayload.url`).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let url = response.notification.request.content.userInfo["url"] as? String
        Task { @MainActor in PushCenter.shared.open(url) }
        completionHandler()
    }
}
