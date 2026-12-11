import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Serverio klaida: `message` — lietuviškas serverio tekstas, rodomas kaip yra (docs/03 „Klaidos").
public struct APIError: Error, LocalizedError, Equatable, Sendable {
    /// HTTP kodas; 0 — nėra ryšio / laiko riba.
    public let status: Int
    public let message: String

    public init(status: Int, message: String) {
        self.status = status
        self.message = message
    }

    public var errorDescription: String? { message }

    public static let offline = APIError(status: 0, message: "Nėra ryšio.")
    public static let generic = "Nepavyko atlikti veiksmo. Bandykite dar kartą."

    /// Modulis išjungtas — skirtuką slėpti, klaidos nerodyti.
    public var isModuleOff: Bool { status == 404 && message == "Modulis išjungtas." }

    /// Klaidos kūnas `{statusCode, message}`; `message` gali būti eilučių masyvas.
    public static func from(status: Int, data: Data) -> APIError {
        struct Body: Decodable {
            let message: Message?
        }
        enum Message: Decodable {
            case one(String)
            case many([String])

            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let s = try? c.decode(String.self) { self = .one(s) } else { self = .many(try c.decode([String].self)) }
            }
        }
        let text: String? = switch (try? JSONDecoder().decode(Body.self, from: data))?.message {
        case let .one(s): s
        case let .many(list): list.joined(separator: "; ")
        case nil: nil
        }
        if let text, !text.isEmpty { return APIError(status: status, message: text) }
        if status >= 500 { return APIError(status: status, message: "Vidinė klaida. Bandykite vėliau.") }
        if status == 401 { return APIError(status: status, message: "Prisijunkite iš naujo.") }
        if status == 413 { return APIError(status: status, message: "Per didelis failas.") }
        return APIError(status: status, message: generic)
    }
}

/// HTTP klientas vienam serveriui ir vienai sesijai. Nekintamas — pasikeitus žetonui kuriamas naujas.
public struct APIClient: Sendable {
    public let baseURL: URL
    public let token: String?
    /// `ios/1.0.0 (7)` — antraštė `X-Keliai-Client`.
    public let client: String
    let session: URLSession

    public init(baseURL: URL, token: String?, client: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.token = token
        self.client = client
        self.session = session
    }

    public func with(token: String?) -> APIClient {
        APIClient(baseURL: baseURL, token: token, client: client, session: session)
    }

    public func url(_ path: String, query: [String: String] = [:]) -> URL {
        var c = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        c.path = (c.path.hasSuffix("/") ? String(c.path.dropLast()) : c.path) + path
        if !query.isEmpty {
            c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return c.url!
    }

    public func request(_ method: String, _ path: String, query: [String: String] = [:], body: Data? = nil,
                        contentType: String? = "application/json") -> URLRequest {
        var r = URLRequest(url: url(path, query: query))
        r.httpMethod = method
        r.timeoutInterval = 30
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue("lt", forHTTPHeaderField: "Accept-Language")
        r.setValue(client, forHTTPHeaderField: "X-Keliai-Client")
        if let token { r.setValue(token, forHTTPHeaderField: "X-Keliai-Session") }
        if let body {
            r.httpBody = body
            if let contentType { r.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        }
        return r
    }

    /// Siunčia užklausą; 2xx → kūnas, kita — `APIError`.
    public func perform(_ request: URLRequest) async throws -> Data {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await load(request)
        } catch {
            throw APIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw APIError.from(status: status, data: data) }
        return data
    }

    private func load(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            session.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let response {
                    continuation.resume(returning: (data ?? Data(), response))
                } else {
                    continuation.resume(throwing: URLError(.badServerResponse))
                }
            }.resume()
        }
    }

    public static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw APIError(status: -1, message: "Netikėtas serverio atsakymas (\(T.self)). Atnaujinkite programėlę.")
        }
    }

    public func get<T: Decodable>(_ path: String, query: [String: String] = [:], as type: T.Type = T.self) async throws -> T {
        try Self.decode(type, try await perform(request("GET", path, query: query)))
    }

    public func send<T: Decodable>(_ method: String, _ path: String, body: some Encodable, as type: T.Type = T.self) async throws -> T {
        let data = try JSONEncoder().encode(body)
        return try Self.decode(type, try await perform(request(method, path, body: data)))
    }

    /// Su kūnu, atsakymas nesvarbus.
    public func run(_ method: String, _ path: String, body: some Encodable) async throws {
        _ = try await perform(request(method, path, body: try JSONEncoder().encode(body)))
    }

    /// Be kūno, atsakymas nesvarbus (pvz. `POST /api/auth/logout` → 204).
    public func run(_ method: String, _ path: String) async throws {
        _ = try await perform(request(method, path))
    }

    /// multipart/form-data: tekstiniai laukai ir failai.
    public func upload<T: Decodable>(_ path: String, fields: [String: String] = [:],
                                     files: [(field: String, name: String, type: String, data: Data)],
                                     as type: T.Type = T.self) async throws -> T {
        let boundary = "keliai-\(UUID().uuidString)"
        var body = Data()
        func line(_ s: String) { body.append(Data((s + "\r\n").utf8)) }
        for (k, v) in fields.sorted(by: { $0.key < $1.key }) {
            line("--\(boundary)")
            line("Content-Disposition: form-data; name=\"\(k)\"")
            line("")
            line(v)
        }
        for f in files {
            line("--\(boundary)")
            line("Content-Disposition: form-data; name=\"\(f.field)\"; filename=\"\(f.name)\"")
            line("Content-Type: \(f.type)")
            line("")
            body.append(f.data)
            line("")
        }
        line("--\(boundary)--")
        let r = request("POST", path, body: body, contentType: "multipart/form-data; boundary=\(boundary)")
        return try Self.decode(type, try await perform(r))
    }
}
