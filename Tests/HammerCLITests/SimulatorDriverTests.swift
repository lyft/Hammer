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

    @Test
    func stateBecomesTraits() {
        let disabled = SystemElement(
            role: "AXButton", identifier: nil, label: "Save", value: nil,
            frame: .zero, children: [], enabled: false
        )
        let selected = SystemElement(
            role: "AXRadioButton", identifier: nil, label: "Week", value: "1",
            frame: .zero, children: [], selected: true
        )
        let plain = SystemElement(
            role: "AXButton", identifier: nil, label: "Cancel", value: nil,
            frame: .zero, children: []
        )

        #expect(disabled.traits == ["button", "notEnabled"])
        #expect(selected.traits == ["selected"])
        #expect(plain.traits == ["button"])
    }

    @Test
    func queriesMatchDisabledElements() throws {
        let save = SystemElement(role: "AXButton", identifier: nil, label: "Save", value: nil, frame: .zero,
                                 children: [], enabled: false)
        let root = SimulatorDriver.root([
            SystemElement(role: "AXApplication", identifier: nil, label: "App", value: nil, frame: .zero,
                          children: [save]),
        ])
        let query = ElementQuery(identifier: nil, label: nil, value: nil, traits: ["notEnabled"])

        #expect(try query.element(in: root).label == "Save")
    }

    @Test
    func customActionsComeFromTheSystemElement() {
        let row = SystemElement(
            role: "AXButton", identifier: nil, label: "Work", value: nil,
            frame: .zero, children: [], actions: ["Edit work shortcut"]
        )
        let plain = SystemElement(
            role: "AXButton", identifier: nil, label: "Cancel", value: nil,
            frame: .zero, children: []
        )

        #expect(row.customActions == ["Edit work shortcut"])
        #expect(plain.customActions.isEmpty)
    }
}
#endif
