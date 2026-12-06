import Foundation

struct HomeAssistant {
    let baseURL: URL
    let token: String

    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    func call(_ domain: String, _ service: String, _ data: [String: Any]) async throws {
        var request = makeRequest("api/services/\(domain)/\(service)")
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: data)
        _ = try await send(request)
    }

    /// Returns the entity's state string and attributes.
    func state(of entity: String) async throws -> (state: String, attributes: [String: Any]) {
        let data = try await send(makeRequest("api/states/\(entity)"))
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let state = json?["state"] as? String else {
            throw Failure(errorDescription: "Unexpected reply from Home Assistant")
        }
        return (state, json?["attributes"] as? [String: Any] ?? [:])
    }

    private func makeRequest(_ path: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path), timeoutInterval: 5)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: return data
        case 401: throw Failure(errorDescription: "Token rejected (401)")
        case 404: throw Failure(errorDescription: "Not found (404). Check the entity IDs.")
        default: throw Failure(errorDescription: "Home Assistant returned \(status)")
        }
    }
}
