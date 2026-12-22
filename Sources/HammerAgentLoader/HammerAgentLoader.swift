import HammerAgent
import OSLog

@MainActor private var agent: HammerAgent?

/// Starts an agent in the app this library was loaded into. The `hammer` tool calls it through the debugger,
/// on a thread of the debugger's choosing, after loading the library into a simulator app with no agent.
///
/// - parameter port:  The port to listen on.
/// - parameter token: The token requests must send, or nil for none.
@_cdecl("hammer_agent_start")
public func startAgent(port: UInt16, token: UnsafePointer<CChar>?) {
    let token = token.map { String(cString: $0) }
    Task { @MainActor in
        guard agent == nil else {
            return
        }

        let started = HammerAgent(port: port, token: token)
        do {
            try await started.start()
            agent = started
        } catch {
            Logger(subsystem: "com.lyft.hammer", category: "agent")
                .error("The Hammer agent could not start: \(String(describing: error), privacy: .public)")
        }
    }
}
