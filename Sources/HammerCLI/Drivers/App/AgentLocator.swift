import Foundation
#if canImport(Glibc)
import Glibc
#endif
import HammerAgentCore

/// Finds the port of the iOS app to drive: the one given, or the one the app's agent registered in its
/// simulator's data, so several apps and simulators can run an agent without a port each.
struct AgentLocator: Sendable {
    /// An agent running in a simulator app.
    struct Agent: Equatable {
        let registration: AgentRegistration
        let udid: String
        let simulatorName: String?

        var summary: String {
            let app = self.registration.bundleIdentifier ?? "process \(self.registration.pid)"
            return "\(app) in \(self.simulatorName ?? self.udid) (--udid \(self.udid), "
                + "--port \(self.registration.port))"
        }
    }

    /// The port asked for with `--port` or `HAMMER_AGENT_PORT`.
    let port: UInt16?

    /// The simulator asked for with `--udid` or `HAMMER_SIMULATOR_UDID`.
    let udid: String?

    /// Where CoreSimulator keeps each simulator, in a directory named by its UDID.
    var devicesDirectory = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Developer/CoreSimulator/Devices")

    var isRunning: @Sendable (Int32) -> Bool = { kill($0, 0) == 0 || errno == EPERM }

    /// Finds the port to connect to.
    ///
    /// - throws: A `ClientError` when several apps run an agent and nothing picks one.
    ///
    /// - returns: The port given, the only running agent's, or the default one for agents that register none.
    func resolvePort() throws -> UInt16 {
        if let port = self.port {
            return port
        }

        let agents = self.agents()
        guard agents.count > 1 else {
            return agents.first?.registration.port ?? AgentEndpoint.defaultPort
        }

        let list = agents.map(\.summary).joined(separator: ", ")
        let simulators = Set(agents.map(\.udid)).count
        guard simulators > 1 else {
            throw ClientError.failed(.init(
                error: "\(agents.count) apps run a Hammer agent in the simulator", code: .failed,
                hint: "Pass --port to pick one of \(list)"))
        }

        throw ClientError.failed(.init(
            error: "\(agents.count) apps run a Hammer agent, in \(simulators) simulators",
            code: .noSimulator,
            hint: "Pass --udid or set \(SimulatorCommands.udidEnvironmentKey) to pick one of \(list)"))
    }

    /// The agents running in the simulator asked for, or in every simulator.
    func agents() -> [Agent] {
        let files = FileManager.default
        let udids = self.udid.map { [$0.uppercased()] }
            ?? ((try? files.contentsOfDirectory(atPath: self.devicesDirectory.path)) ?? []).sorted()
        return udids.flatMap { udid -> [Agent] in
            let device = self.devicesDirectory.appending(path: udid)
            let directory = AgentRegistration.directory(inSimulatorData: device.appending(path: "data"))
            let names = ((try? files.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
            return names.compactMap { name -> Agent? in
                let file = directory.appending(path: name)
                guard let data = try? Data(contentsOf: file),
                      let registration = try? JSONDecoder().decode(AgentRegistration.self, from: data)
                else {
                    return nil
                }

                guard self.isRunning(registration.pid) else {
                    // The app quit without stopping its agent
                    try? files.removeItem(at: file)
                    return nil
                }

                return Agent(registration: registration, udid: udid,
                             simulatorName: Self.simulatorName(of: device))
            }
        }
    }

    private static func simulatorName(of device: URL) -> String? {
        guard let data = try? Data(contentsOf: device.appending(path: "device.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
        else {
            return nil
        }

        return (plist as? [String: Any])?["name"] as? String
    }
}

/// Runs commands inside an iOS app through its agent, finding the agent's port at each call, since an MCP
/// server outlives the apps it drives.
struct AppDriver: Driver {
    let locator: AgentLocator
    let token: String?

    func catalog() async -> DriverCatalog {
        do {
            return try await self.client().catalog()
        } catch {
            let reason = (error as? ClientError)?.description ?? String(describing: error)
            return DriverCatalog(commands: BuiltinCommands.all, note: """
                \(reason), so these are only the builtin commands. Commands the app adds appear once one is \
                picked.
                """)
        }
    }

    func callableCommands() async throws -> [CommandDescriptor] {
        return try await self.client().callableCommands()
    }

    func run(_ name: String, arguments: [String: JSONValue]) async throws -> Data {
        return try await self.client().run(name, arguments: arguments)
    }

    private func client() throws -> AgentClient {
        return AgentClient(port: try self.locator.resolvePort(), token: self.token)
    }
}
