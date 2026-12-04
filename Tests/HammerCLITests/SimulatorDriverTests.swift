#if os(macOS)
@testable import HammerCLI
import Testing

private func application(_ label: String, buttons: [String]) -> SystemElement {
    let children = buttons.map {
        SystemElement(role: "AXButton", identifier: nil, label: $0, value: nil, frame: .zero, children: [])
    }

    return SystemElement(role: "AXApplication", identifier: nil, label: label, value: nil, frame: .zero,
                         children: children)
}

struct SimulatorDriverTests {
    @Test
    func queriesFindElementsInEveryApp() throws {
        let root = SimulatorDriver.root([
            application("Bike Share", buttons: ["Log in"]),
            application("Safari", buttons: ["Not Now", "Save"]),
        ])
        let query = ElementQuery(identifier: nil, label: "Save", value: nil, traits: ["button"])

        #expect(try query.element(in: root).label == "Save")
    }
}
#endif
