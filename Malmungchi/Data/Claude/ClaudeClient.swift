import Foundation

enum ClaudeClientError: Error, Equatable {
    case unauthorized
    case rateLimited
    case network(String)
    case requestFailed(status: Int, message: String?)
    case notJSON(String)
}

/// Claude Messages API 호출. 무엇을 보낼지는 쓰는 쪽이 정한다.
struct ClaudeClient {
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    let session: URLSession

    /// 쿠키·캐시·자격 증명을 남기지 않는 세션.
    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 120
        return URLSession(configuration: configuration)
    }

    func send(_ body: [String: Any], apiKey: String) async throws -> [String: Any] {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ClaudeClientError.network(error.localizedDescription)
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            switch status {
            case 401, 403: throw ClaudeClientError.unauthorized
            case 429: throw ClaudeClientError.rateLimited
            default: throw ClaudeClientError.requestFailed(status: status, message: Self.errorMessage(in: data))
            }
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClaudeClientError.notJSON(String(decoding: data, as: UTF8.self))
        }
        return json
    }

    /// 생각 블록을 건너뛰고 답의 글만 모은다.
    static func text(of response: [String: Any]) -> String? {
        let texts = (response["content"] as? [[String: Any]] ?? [])
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
        return texts.isEmpty ? nil : texts.joined()
    }

    private static func errorMessage(in data: Data) -> String? {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (json?["error"] as? [String: Any])?["message"] as? String
    }
}
