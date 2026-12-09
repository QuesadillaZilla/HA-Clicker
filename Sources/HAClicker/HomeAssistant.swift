import Foundation

struct HomeAssistant {
    let baseURL: URL
    let token: String

    /// Never follows redirects: the token goes only to the address in Settings, never on
    /// to another host or from https down to http. Home Assistant's API doesn't redirect.
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    /// What went wrong reaching Home Assistant, and what to do about it.
    func explain(_ error: URLError) -> String {
        let host = baseURL.host() ?? "the server"
        switch error.code {
        case .timedOut:
            return "Home Assistant didn’t answer in time. Check that it’s running."
        case .cannotFindHost, .dnsLookupFailed:
            return "Can’t find \(host). Check the server address in Settings."
        case .notConnectedToInternet, .networkConnectionLost:
            return "Your Mac is offline. Check its network connection."
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid, .secureConnectionFailed:
            return "Can’t make a secure connection to \(host). Check the server address in Settings."
        default:
            return "Can’t reach Home Assistant at \(host). Check that your Mac is on the same network."
        }
    }

    /// The body is Sendable: requests are sent off the main actor.
    func call(_ domain: String, _ service: String, _ data: [String: any Sendable]) async throws {
        var request = makeRequest("api/services/\(domain)/\(service)")
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: data)
        _ = try await send(request)
    }

    /// Returns the entity's state string and attributes.
    func state(of entity: String) async throws -> (state: String, attributes: [String: Any]) {
        let data = try await send(makeRequest("api/states/\(entity)"))
        // A proxy's HTML page is "not understood", not a Cocoa parsing error.
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard let state = json?["state"] as? String else {
            throw Failure(errorDescription: "Home Assistant sent a reply HA-Clicker doesn’t understand. Check the entity IDs in Settings.")
        }
        return (state, json?["attributes"] as? [String: Any] ?? [:])
    }

    /// Every entity Home Assistant has. Also proves the address and token work.
    func entityIDs() async throws -> [String] {
        // Every Home Assistant has this page, so a 404 means the address is something else.
        let data = try await send(makeRequest("api/states"),
                                  notFound: "That address answered, but not like Home Assistant. Check the server address.")
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            throw Failure(errorDescription: "That address answered, but not like Home Assistant. Check the server address.")
        }
        return list.compactMap { $0["entity_id"] as? String }.sorted()
    }

    private func makeRequest(_ path: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path), timeoutInterval: 5)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    /// `notFound` is what a 404 means for this request: by default, a wrong entity ID.
    private func send(_ request: URLRequest,
                      notFound: String = "Home Assistant doesn’t know this device’s entities. Check the entity IDs in Settings.")
        async throws -> Data {
        let (data, response) = try await Self.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: return data
        case 300..<400:
            throw Failure(errorDescription: "That address redirects somewhere else. Enter the address Home Assistant itself uses, such as https://homeassistant.example.com.")
        case 401, 403:
            throw Failure(errorDescription: "Home Assistant didn’t accept the access token. Make a new one and paste it in Settings.")
        case 404:
            throw Failure(errorDescription: notFound)
        default:
            throw Failure(errorDescription: "Home Assistant couldn’t do that (error \(status)). Try again in a moment.")
        }
    }
}
