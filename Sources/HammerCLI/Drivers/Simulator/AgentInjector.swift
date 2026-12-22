#if os(macOS)
import Foundation
import HammerAgentCore

/// Loads the agent into the frontmost app of a simulator, for apps that link no agent, by attaching the
/// debugger to the running app for a moment. Simulator apps are processes of the Mac, so nothing is
/// installed and the app doesn't restart.
struct AgentInjector: Sendable {
    /// The function of `HammerAgentLoader` that starts the agent.
    static let startFunction = "hammer_agent_start"

    /// The process at the front when no app is.
    private static let homeScreen = "SpringBoard"

    /// What `lldb` prints when it may not attach to the process.
    private static let attachFailure = "attach failed"

    /// How long the debugger may take to attach, load the library and detach.
    private static let debuggerTimeout: TimeInterval = 60

    /// How long the agent may take to listen once the debugger detached.
    private static let startTimeout: Duration = .seconds(10)

    /// The simulator, or nil for `HAMMER_SIMULATOR_UDID` or the only booted one.
    let udid: String?

    /// Why the agent could not be loaded, and what to do about it.
    struct Failure: Error {
        let reason: String
        let hint: String?
    }

    /// Loads the library into the frontmost app and waits for its agent to listen.
    ///
    /// - parameter library: The path of the agent library.
    /// - parameter client:  The client of the agent to start, with its port and token.
    ///
    /// - throws: A `Failure` if the app can't be found, attached to, or its agent doesn't start.
    ///
    /// - returns: The name of the app's process.
    func load(_ library: String, for client: AgentClient) async throws -> String {
        let pid: Int32
        do {
            pid = try await SimulatorAccessibility.frontmostProcess(of: CoreSimulator.device(udid: self.udid))
        } catch let error as ClientError {
            throw Failure(reason: error.description, hint: error.hint)
        }

        let name = Self.processName(pid)
        guard name != Self.homeScreen else {
            throw Failure(reason: "no app is at the front of the simulator",
                          hint: "Launch the app to drive, or bring it to the front")
        }

        let arguments = Self.debuggerArguments(pid: pid, library: library, port: client.port,
                                               token: client.token)
        let output = try await Self.runDebugger(arguments)
        guard !output.contains(Self.attachFailure) else {
            throw Self.failure(in: name, debuggerOutput: output)
        }

        let deadline = ContinuousClock.now + Self.startTimeout
        while ContinuousClock.now < deadline {
            do {
                _ = try await client.commands()
                return name
            } catch ClientError.unreachable {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                // It listens, and the command reports what is wrong, such as a token it doesn't take
                return name
            }
        }

        throw Self.failure(in: name, debuggerOutput: output)
    }

    /// The arguments for `lldb` to attach to the process, load the library, start the agent and detach.
    static func debuggerArguments(pid: Int32, library: String, port: UInt16, token: String?) -> [String] {
        let token = token.map(self.literal) ?? "(const char *)0"
        let start = "((void (*)(unsigned short, const char *))dlsym(library, \"\(self.startFunction)\"))"
        // Its value is the reason the library didn't load, which the debugger prints
        let expression = """
            void *library = (void *)dlopen(\(self.literal(library)), 2); \
            library ? (\(start)(\(port), \(token)), (char *)0) : (char *)dlerror()
            """
        return ["-x", "--batch", "-p", "\(pid)", "-o", "expression -l c -- \(expression)", "-o", "detach"]
    }

    /// Explains a debugger run that left no agent listening.
    static func failure(in name: String, debuggerOutput: String) -> Failure {
        if debuggerOutput.contains(self.attachFailure) {
            return Failure(reason: "the debugger can't attach to \(name)", hint: """
                Bring the app to drive to the front. Apple's own apps can't be attached to, nor can an app \
                another debugger is attached to, such as Xcode's: stop it there, or add HammerAgent to the app
                """)
        }

        // The expression's value, such as `(char *) $0 = 0x… "image not found"`, or the debugger's errors
        let lines = debuggerOutput.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let detail = lines.last { $0.hasPrefix("(char *)") && $0.hasSuffix("\"") }
            ?? lines.last { $0.hasPrefix("error:") }
        return Failure(reason: "the agent didn't start in \(name)" + (detail.map { ": \($0)" } ?? ""),
                       hint: "Check the app's log for the agent's error, such as a port another app uses")
    }

    private static func literal(_ string: String) -> String {
        let escaped = string.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func processName(_ pid: Int32) -> String {
        let path = String(unsafeUninitializedCapacity: Int(MAXPATHLEN)) { buffer in
            Int(max(0, proc_pidpath(pid, buffer.baseAddress, UInt32(buffer.count))))
        }
        return path.isEmpty ? "process \(pid)" : URL(filePath: path).lastPathComponent
    }

    /// Runs the selected Xcode's `lldb` and returns what it printed.
    private static func runDebugger(_ arguments: [String]) async throws -> String {
        return try await withCheckedThrowingContinuation { continuation in
            Thread {
                let process = Process()
                let pipe = Pipe()
                process.executableURL = URL(filePath: "/usr/bin/lldb")
                process.arguments = arguments
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = pipe
                process.standardError = pipe
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: Failure(reason: "lldb can't run: \(error)",
                                                          hint: "Install Xcode's command line tools"))
                    return
                }

                // A debugger that exits detaches from the app
                let timeout = DispatchWorkItem { process.terminate() }
                DispatchQueue.global().asyncAfter(deadline: .now() + self.debuggerTimeout, execute: timeout)
                let output = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                timeout.cancel()
                continuation.resume(returning: String(bytes: output, encoding: .utf8) ?? "")
            }.start()
        }
    }
}
#endif
