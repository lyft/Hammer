#if os(macOS)
import Foundation
import HammerAgentCore

/// Runs commands inside an iOS app through its agent, and loads an agent into the simulator's frontmost
/// app when none listens, so apps that don't link HammerAgent are driven the same way.
struct SimulatorAppDriver: Driver {
    let client: AgentClient
    let injector: AgentInjector
    var environment = ProcessInfo.processInfo.environment

    func catalog() async -> DriverCatalog {
        return await self.client.catalog()
    }

    func callableCommands() async throws -> [CommandDescriptor] {
        return try await self.client.callableCommands()
    }

    func run(_ name: String, arguments: [String: JSONValue]) async throws -> Data {
        do {
            return try await self.client.run(name, arguments: arguments)
        } catch ClientError.unreachable(let port) {
            guard let library = try AgentLibrary.path(environment: self.environment) else {
                throw ClientError.unreachable(port: port)
            }

            do {
                let app = try await self.injector.load(library, for: self.client)
                FileHandle.standardError.write(Data("""
                    note: No agent was listening on port \(port), so hammer loaded one into \(app)\n
                    """.utf8))
            } catch let failure as AgentInjector.Failure {
                throw ClientError.agentNotLoaded(port: port, failure)
            }

            return try await self.client.run(name, arguments: arguments)
        }
    }
}

extension ClientError {
    /// No agent listens on the port, and one could not be loaded into the simulator's app.
    static func agentNotLoaded(port: UInt16, _ failure: AgentInjector.Failure) -> ClientError {
        return .failed(AgentErrorBody(
            error: """
                \(ClientError.unreachable(port: port).description), and hammer couldn't load one into the \
                simulator's app: \(failure.reason)
                """,
            code: .unreachable, hint: failure.hint))
    }
}
#endif
