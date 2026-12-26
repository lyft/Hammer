import Foundation
import HammerAgentCore
@testable import HammerCLI
import Testing

struct AgentLocatorTests {
    private let devices = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    private func register(port: UInt16, pid: Int32, bundleIdentifier: String, udid: String) throws {
        let registration = AgentRegistration(port: port, pid: pid, bundleIdentifier: bundleIdentifier)
        let file = registration.file(inSimulatorData: self.devices.appending(path: "\(udid)/data"))
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(registration).write(to: file)
    }

    private func locator(port: UInt16? = nil, udid: String? = nil, running: Set<Int32> = [1, 2])
        -> AgentLocator
    {
        return AgentLocator(port: port, udid: udid, devicesDirectory: self.devices,
                            isRunning: { running.contains($0) })
    }

    @Test
    func defaultPortWhenNoAgentRegistered() throws {
        #expect(try self.locator().resolvePort() == AgentEndpoint.defaultPort)
    }

    @Test
    func onlyRunningAgentIsFound() throws {
        try self.register(port: 50123, pid: 1, bundleIdentifier: "com.example.bikes", udid: "AAAA")

        #expect(try self.locator().resolvePort() == 50123)
    }

    @Test
    func portGivenWinsOverRegistrations() throws {
        try self.register(port: 50123, pid: 1, bundleIdentifier: "com.example.bikes", udid: "AAAA")

        #expect(try self.locator(port: 9900).resolvePort() == 9900)
    }

    @Test
    func agentOfAnAppThatQuitIsForgotten() throws {
        try self.register(port: 9876, pid: 1, bundleIdentifier: "com.example.bikes", udid: "AAAA")
        try self.register(port: 50123, pid: 2, bundleIdentifier: "com.example.cars", udid: "AAAA")

        #expect(try self.locator(running: [2]).resolvePort() == 50123)
        #expect(self.locator().agents().map(\.registration.pid) == [2])
    }

    @Test
    func simulatorPicksAmongAgentsInSeveral() throws {
        try self.register(port: 9876, pid: 1, bundleIdentifier: "com.example.bikes", udid: "AAAA")
        try self.register(port: 50123, pid: 2, bundleIdentifier: "com.example.bikes", udid: "BBBB")

        #expect(try self.locator(udid: "bbbb").resolvePort() == 50123)
        let error = #expect(throws: ClientError.self) { try self.locator().resolvePort() }
        #expect(error?.code == .noSimulator)
        #expect(error?.hint?.contains("com.example.bikes in BBBB (--udid BBBB, --port 50123)") == true)
    }

    @Test
    func severalAgentsInOneSimulatorNeedAPort() throws {
        try self.register(port: 9876, pid: 1, bundleIdentifier: "com.example.bikes", udid: "AAAA")
        try self.register(port: 50123, pid: 2, bundleIdentifier: "com.example.cars", udid: "AAAA")

        let error = #expect(throws: ClientError.self) { try self.locator(udid: "AAAA").resolvePort() }
        #expect(error?.code == .failed)
        #expect(error?.description == "2 apps run a Hammer agent in the simulator")
    }
}
