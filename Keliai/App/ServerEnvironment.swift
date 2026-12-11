import Foundation

/// Serveris, prie kurio jungiasi programėlė. Numatytasis — pilotas (app-test, tikri duomenys);
/// kūrimo (app-dev) — išgalvoti duomenys bandymams.
struct ServerEnvironment: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let url: URL

    static let pilot = ServerEnvironment(id: "pilot", title: "Pilotas",
                                         url: URL(string: "https://app-test.tkeliai.lt")!)
    static let dev = ServerEnvironment(id: "dev", title: "Kūrimo aplinka",
                                       url: URL(string: "https://app-dev.tkeliai.lt")!)
    static let known: [ServerEnvironment] = [pilot, dev]

    var host: String { url.host ?? url.absoluteString }

    /// Pasirinktas serveris (įsimenamas telefone).
    static var current: ServerEnvironment {
        get {
            guard let data = UserDefaults.standard.data(forKey: "server"),
                  let value = try? JSONDecoder().decode(ServerEnvironment.self, from: data)
            else { return .pilot }
            return value
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "server")
        }
    }

    /// Savas adresas (pvz. šakos peržiūra) — tik https.
    static func custom(_ text: String) -> ServerEnvironment? {
        var t = text.trimmingCharacters(in: .whitespaces)
        if !t.contains("://") { t = "https://" + t }
        guard let url = URL(string: t), url.scheme == "https", let host = url.host, host.contains(".") else { return nil }
        return ServerEnvironment(id: "custom", title: host, url: URL(string: "https://\(host)")!)
    }
}
