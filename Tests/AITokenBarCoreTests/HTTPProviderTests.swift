import XCTest
@testable import AITokenBarCore

actor MockTransport: HTTPTransport {
    private var handlers: [(HTTPRequest) -> HTTPResponse] = []
    private(set) var requests: [HTTPRequest] = []

    func enqueue(status: Int, json: String) {
        handlers.append { _ in HTTPResponse(statusCode: status, data: Data(json.utf8)) }
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        guard !handlers.isEmpty else { throw HTTPTransportError.invalidResponse }
        return handlers.removeFirst()(request)
    }
}

struct StaticCredentials: CredentialProviding {
    var values: [String: String]
    func secret(for account: String) -> String? { values[account] }
}

final class HTTPProviderTests: XCTestCase {
    func testOllamaParsesRunningAndInstalledModels() async {
        let transport = MockTransport()
        await transport.enqueue(status: 200, json: #"{"models":[{"name":"synth-mini","model":"synth-mini"}]}"#)
        await transport.enqueue(status: 200, json: #"{"models":[{"name":"synth-mini"},{"name":"synth-base"}]}"#)
        let provider = OllamaProvider(baseURL: URL(string: "http://localhost:11434")!, transport: transport)
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertTrue(row.detail.contains("1 running"))
        let count = await transport.requests.count
        XCTAssertEqual(count, 2)
    }

    func testOllamaUnreachableIsError() async {
        let transport = MockTransport()
        let provider = OllamaProvider(baseURL: URL(string: "http://localhost:11434")!, transport: transport)
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .error)
    }

    func testOpenAIUsageAndCosts() async {
        let transport = MockTransport()
        await transport.enqueue(status: 200, json: """
        {"data":[{"results":[{"input_tokens":100,"output_tokens":40,"input_cached_tokens":10}]}],"has_more":false}
        """)
        await transport.enqueue(status: 200, json: """
        {"data":[{"results":[{"amount":{"value":1.25,"currency":"usd"}}]}],"has_more":false}
        """)
        let provider = OpenAIOrgProvider(
            credentials: StaticCredentials(values: [ProviderID.openAIOrg: "test-openai-admin"]),
            transport: transport,
            budgetUSD: 10
        )
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.costUSD, 1.25)
        XCTAssertEqual(row.tokens?.input, 100)
        XCTAssertEqual(row.tokens?.output, 40)
        XCTAssertEqual(row.percentUsed ?? 0, 12.5, accuracy: 0.01)
        let requests = await transport.requests
        XCTAssertTrue(requests.allSatisfy { $0.headers["Authorization"]?.contains("test-openai-admin") == true })
    }

    func testOpenAIMissingKeyNeedsSetup() async {
        let provider = OpenAIOrgProvider(
            credentials: EmptyCredentials(),
            transport: MockTransport(),
            budgetUSD: nil
        )
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .needsSetup)
        XCTAssertTrue(row.errorMessage?.contains("Organization Admin Key") == true)
    }

    func testAnthropicUsageAndCostCents() async {
        let transport = MockTransport()
        await transport.enqueue(status: 200, json: """
        {"data":[{"results":[{"uncached_input_tokens":20,"output_tokens":8,"cache_read_input_tokens":4,"cache_creation":{"ephemeral_5m_input_tokens":1,"ephemeral_1h_input_tokens":2}}]}],"has_more":false}
        """)
        await transport.enqueue(status: 200, json: """
        {"data":[{"results":[{"amount":"250","currency":"USD"}]}],"has_more":false}
        """)
        let provider = AnthropicOrgProvider(
            credentials: StaticCredentials(values: [ProviderID.anthropicOrg: "test-anthropic-admin"]),
            transport: transport,
            budgetUSD: nil
        )
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.tokens?.input, 20)
        XCTAssertEqual(row.tokens?.cacheWrite, 3)
        XCTAssertEqual(row.costUSD ?? 0, 2.50, accuracy: 0.001)
    }

    func testRunPodReadOnlyBillingQuery() async {
        let transport = MockTransport()
        await transport.enqueue(status: 200, json: #"{"data":{"myself":{"clientBalance":12.5,"currentSpendPerHr":0.4}}}"#)
        let provider = RunPodProvider(
            credentials: StaticCredentials(values: [ProviderID.runpod: "test-runpod-readonly"]),
            transport: transport
        )
        let row = await provider.fetch()
        XCTAssertEqual(row.status, .ok)
        XCTAssertTrue(row.detail.contains("$12.50 left"))
        let requests = await transport.requests
        let body = String(data: requests[0].body ?? Data(), encoding: .utf8) ?? ""
        XCTAssertTrue(body.contains("clientBalance"))
        XCTAssertFalse(body.contains("email"))
        XCTAssertFalse(body.lowercased().contains("mutation"))
    }

    func testOpenAIParserPaginationFlag() throws {
        let data = Data(#"{"data":[],"has_more":true,"next_page":"abc"}"#.utf8)
        let parsed = try OpenAIParser.usage(from: data)
        XCTAssertEqual(parsed.nextPage, "abc")
    }
}
