import HammerAgent
import XCTest

@MainActor
final class AgentServerTests: XCTestCase {
    func testTakesAFreePortWhenAnotherAgentHasTheDefaultOne() async throws {
        let first = HammerAgent(port: nil, token: nil)
        let second = HammerAgent(port: nil, token: nil)
        try await first.start()
        try await second.start()
        defer {
            first.stop()
            second.stop()
        }

        let firstPort = try XCTUnwrap(first.port)
        let secondPort = try XCTUnwrap(second.port)
        XCTAssertNotEqual(firstPort, secondPort)
    }

    func testPortGivenIsNotReplacedWhenTaken() async throws {
        let first = HammerAgent(port: 0, token: nil)
        try await first.start()
        defer { first.stop() }

        let second = HammerAgent(port: try XCTUnwrap(first.port), token: nil)
        do {
            try await second.start()
            XCTFail("Expected the port to be in use")
        } catch {
            XCTAssertNil(second.port)
        }
    }

    func testRegistersItsPortInTheSimulatorUntilStopped() async throws {
        let key = AgentRegistration.simulatorDataEnvironmentKey
        let simulatorData = URL(fileURLWithPath: try XCTUnwrap(ProcessInfo.processInfo.environment[key]))
        let agent = HammerAgent(port: 0, token: nil)
        try await agent.start()

        let pid = ProcessInfo.processInfo.processIdentifier
        let file = AgentRegistration(port: 0, pid: pid, bundleIdentifier: nil)
            .file(inSimulatorData: simulatorData)
        let registration = try JSONDecoder().decode(AgentRegistration.self, from: Data(contentsOf: file))
        XCTAssertEqual(registration.port, agent.port)
        XCTAssertEqual(registration.pid, pid)

        agent.stop()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testServesRequestsWhenAllowingRemoteConnections() async throws {
        let agent = HammerAgent(port: 0, token: "secret")
        try await agent.start(allowsRemoteConnections: true)
        defer { agent.stop() }

        let (_, status) = try await agent.request("GET", AgentEndpoint.commandsPath,
                                                  headers: ["Authorization": "Bearer secret"])
        XCTAssertEqual(status, 200)
    }

    func testRefusesRemoteConnectionsWithoutToken() async throws {
        let agent = HammerAgent(port: 0, token: nil)
        do {
            try await agent.start(allowsRemoteConnections: true)
            XCTFail("Expected the agent to refuse to start")
        } catch AgentStartError.remoteConnectionsWithoutToken {
            XCTAssertNil(agent.port)
        }
    }

    func testRequiresToken() async throws {
        let agent = HammerAgent(port: 0, token: "secret")
        try await agent.start()
        defer { agent.stop() }

        for (authorization, expectedStatus) in [(nil, 401), ("Bearer wrong!", 401), ("Bearer secret", 200)] {
            let headers = authorization.map { ["Authorization": $0] } ?? [:]
            let (data, status) = try await agent.request("GET", AgentEndpoint.commandsPath, headers: headers)
            XCTAssertEqual(status, expectedStatus, String(bytes: data, encoding: .utf8) ?? "")
        }
    }

    func testRejectsBrowserRequests() async throws {
        let agent = HammerAgent(port: 0, token: nil)
        try await agent.start()
        defer { agent.stop() }

        let body = try JSONEncoder().encode([String: JSONValue]())
        let path = AgentEndpoint.commandPath("describe")
        let (_, originStatus) = try await agent.request(
            "POST", path, body: body,
            headers: ["Content-Type": "application/json", "Origin": "https://example.com"])
        XCTAssertEqual(originStatus, 403)

        let (_, formStatus) = try await agent.request("POST", path, body: body,
                                                      headers: ["Content-Type": "text/plain"])
        XCTAssertEqual(formStatus, 415)

        let port = try XCTUnwrap(agent.port)
        let rebinding = try await agent.rawRequest("GET /commands HTTP/1.1\r\nHost: example.com:\(port)")
        XCTAssertEqual(rebinding, 403)
        let address = try await agent.rawRequest("GET /commands HTTP/1.1\r\nHost: 127.0.0.1:\(port)")
        XCTAssertEqual(address, 200)
    }

    func testRejectsAnInvalidContentLength() async throws {
        let agent = HammerAgent(port: 0, token: nil)
        try await agent.start()
        defer { agent.stop() }

        let port = try XCTUnwrap(agent.port)
        for length in ["-1", "abc", "99999999999999999999"] {
            let status = try await agent.rawRequest("""
                POST /commands/describe HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\
                Content-Type: application/json\r\nContent-Length: \(length)
                """)
            XCTAssertEqual(status, 400, length)
        }
    }
}
