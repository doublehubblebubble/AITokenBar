import Foundation

public struct OllamaProvider: UsageProvider {
    public let id = ProviderID.ollama
    public let displayName = "Ollama"
    public let tier = ProviderTier.local

    private let baseURL: URL
    private let transport: any HTTPTransport

    public init(baseURL: URL, transport: any HTTPTransport) {
        self.baseURL = baseURL
        self.transport = transport
    }

    public func fetch() async -> AccountUsage {
        do {
            let runningModels = try await listModels(path: "/api/ps")
            let installedModels = try await listModels(path: "/api/tags")
            let runningNames = runningModels.prefix(3).joined(separator: ", ")
            let detail: String
            if runningModels.isEmpty {
                detail = "Idle · \(installedModels.count) models"
            } else if runningNames.isEmpty {
                detail = "\(runningModels.count) running · \(installedModels.count) models"
            } else {
                detail = "\(runningModels.count) running · \(runningNames)"
            }
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: detail,
                status: .ok
            )
        } catch {
            return AccountUsage(
                id: id,
                name: displayName,
                tier: tier,
                detail: "Unreachable",
                status: .error,
                errorMessage: "Ollama did not respond at the configured local URL."
            )
        }
    }

    private func listModels(path: String) async throws -> [String] {
        let root = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: root + path) else { throw HTTPTransportError.invalidResponse }
        let response = try await transport.send(HTTPRequest(url: url, timeout: 3))
        guard response.statusCode == 200 else { throw HTTPTransportError.status(response.statusCode) }
        guard let object = try JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              let models = object["models"] as? [[String: Any]] else {
            return []
        }
        return models.compactMap { model in
            (model["name"] as? String) ?? (model["model"] as? String)
        }
    }
}
