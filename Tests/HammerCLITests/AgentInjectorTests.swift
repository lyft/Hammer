#if os(macOS)
@testable import HammerCLI
import Testing

struct AgentInjectorTests {
    @Test
    func debuggerLoadsTheLibraryAndStartsTheAgent() {
        let arguments = AgentInjector.debuggerArguments(pid: 42, library: "/tmp/Hammer Agent.dylib",
                                                        port: 9876, token: nil)

        #expect(arguments.prefix(5) == ["-x", "--batch", "-p", "42", "-o"])
        #expect(arguments.last == "detach")
        #expect(arguments[5].contains(#"dlopen("/tmp/Hammer Agent.dylib", 2)"#))
        #expect(arguments[5].contains(#"dlsym(library, "hammer_agent_start"))(9876, (const char *)0)"#))
    }

    @Test
    func debuggerPassesTheTokenAsALiteral() {
        let arguments = AgentInjector.debuggerArguments(pid: 42, library: "/tmp/agent.dylib", port: 9900,
                                                        token: #"se"cr\et"#)

        #expect(arguments[5].contains(#"(9900, "se\"cr\\et")"#))
    }

    @Test
    func refusedAttachSaysWhichAppsCanBeAttachedTo() {
        let failure = AgentInjector.failure(in: "SpringBoard", debuggerOutput: """
            (lldb) process attach --pid 42
            error: attach failed: attach failed (Not allowed to attach to process.)
            """)

        #expect(failure.reason == "the debugger can't attach to SpringBoard")
        #expect(failure.hint?.contains("Bring the app to drive to the front") == true)
    }

    @Test
    func libraryThatDidNotLoadReportsTheLoadersReason() {
        let failure = AgentInjector.failure(in: "Bike Share", debuggerOutput: """
            (lldb) expression -l c -- void *library = (void *)dlopen("/tmp/agent.dylib", 2)
            (char *) $0 = 0x0000000102f04080 "dlopen(/tmp/agent.dylib, 0x0002): tried: '/tmp/agent.dylib'"
            (lldb) detach
            """)

        #expect(failure.reason.hasPrefix("the agent didn't start in Bike Share: (char *) $0"))
        #expect(failure.reason.hasSuffix(#"tried: '/tmp/agent.dylib'""#))
    }

    @Test
    func failureToLoadKeepsTheUnreachableCode() {
        let failure = AgentInjector.Failure(reason: "No simulator is booted", hint: "Boot a simulator first")
        let body = ClientError.agentNotLoaded(port: 9876, failure).body

        #expect(body.code == .unreachable)
        #expect(body.hint == "Boot a simulator first")
        #expect(body.error == """
            No Hammer agent is listening on 127.0.0.1:9876, and hammer couldn't load one into the \
            simulator's app: No simulator is booted
            """)
    }
}
#endif
