#if os(macOS)
import AppKit
import CoreGraphics
import Foundation

@objc private protocol AXPTranslatorClass {
    func sharedInstance() -> AXPTranslator
}

@objc private protocol AXPTranslator {
    var bridgeTokenDelegate: AnyObject? { get set }

    @objc(frontmostApplicationWithDisplayId:bridgeDelegateToken:)
    func frontmostApplication(displayID: UInt32, bridgeDelegateToken: String) -> AXPTranslationObject?

    @objc(macPlatformElementFromTranslation:)
    func macPlatformElement(from translation: AXPTranslationObject) -> AXPMacPlatformElement?

    @objc(objectAtPoint:displayId:bridgeDelegateToken:)
    func object(at point: CGPoint, displayID: UInt32, bridgeDelegateToken: String) -> AXPTranslationObject?

    @objc(translationApplicationObjectForPid:)
    func translationApplicationObject(pid: Int32) -> AXPTranslationObject?
}

@objc private protocol AXPTranslationObject {
    var bridgeDelegateToken: String? { get set }
    var pid: Int32 { get }
}

@objc private protocol AXPTranslatorRequestClass {
    @objc(requestWithTranslation:)
    func request(with translation: AXPTranslationObject) -> AXPTranslatorRequest
}

@objc private protocol AXPTranslatorRequest {
    var requestType: Int { get set }
    var attributeType: Int { get set }
    var clientType: Int { get set }
}

@objc private protocol AXPTranslatorResponse {
    var resultData: AnyObject? { get }
}

@objc private protocol AXPMacPlatformElement {
    var translation: AXPTranslationObject { get }
    var accessibilityRole: String? { get }
    var accessibilityIdentifier: String? { get }
    var accessibilityLabel: String? { get }
    var accessibilityValue: Any? { get }
    var accessibilityFrame: CGRect { get }
    var accessibilityChildren: [AnyObject]? { get }
    @objc(isAccessibilityEnabled) var accessibilityEnabled: Bool { get }
    @objc(isAccessibilitySelected) var accessibilitySelected: Bool { get }
    var accessibilityCustomActions: [AnyObject]? { get }
}

/// An accessibility element on the simulator's screen, from outside the app.
struct SystemElement {
    let role: String
    let identifier: String?
    let label: String?
    let value: String?
    /// The frame in screen points.
    let frame: CGRect
    let children: [SystemElement]
    /// Whether the element takes actions: false for a disabled control, which the app gives `notEnabled`.
    var enabled = true
    /// Whether the element is selected, which the app gives with the `selected` trait.
    var selected = false
    /// The names of the element's custom accessibility actions, such as a row's `Edit work shortcut`.
    var actions: [String] = []
    /// The process identifier, which only an application element has.
    var pid: Int32?
}

/// Reads the frontmost accessibility tree of the simulator, which includes SpringBoard's alerts, and the
/// trees of other apps drawn over it, such as the view service that shows the Save Password sheet.
enum SimulatorAccessibility {
    /// The apps that host simulators: Simulator.app, and Device Hub, which replaces it from Xcode 27.
    private static let simulatorHosts = ["com.apple.iphonesimulator", "com.apple.dt.Devices"]

    /// The columns and rows of points hit tested to find apps drawn over the frontmost one. Hit tests only
    /// find elements, not the empty space between them, so the rows are closer than a button is tall.
    private static let hitTestColumns = 7
    private static let hitTestRows = 22

    /// Hit tests stop starting after this long, so a device that stops answering doesn't hold up every point.
    private static let hitTestDuration: TimeInterval = 2

    /// The type of `AXPTranslatorRequest` that reads an attribute.
    private static let attributeRequestType = 2

    /// The attribute of the element VoiceOver focuses first, which can be in a view service drawn over the
    /// app. It's looked up by name since its number is the framework's own.
    private static let firstElementForFocusAttribute: Int? = {
        typealias AttributeToString = @convention(c) (Int) -> Unmanaged<AnyObject>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXPAttributeToString") else {
            return nil
        }

        let attributeToString = unsafeBitCast(symbol, to: AttributeToString.self)
        return (0..<512).first {
            attributeToString($0)?.takeUnretainedValue() as? String == "AXPAttributeFirstElementForFocus"
        }
    }()

    /// Takes a snapshot of the elements of the frontmost application and of the apps on screen over it.
    ///
    /// - parameter device: The booted device.
    ///
    /// - throws: A `ClientError` if the tree could not be read.
    ///
    /// - returns: The application elements, the frontmost first.
    static func snapshot(of device: SimDevice) async throws -> [SystemElement] {
        let screenSize = device.screenSize
        return try await self.read(from: device) { bridge in
            try self.applicationElements(through: bridge, screenSize: screenSize)
        }
    }

    /// Finds the process of the frontmost application, without reading its elements.
    ///
    /// - parameter device: The booted device.
    ///
    /// - throws: A `ClientError` if the application could not be read.
    ///
    /// - returns: The process identifier.
    static func frontmostProcess(of device: SimDevice) async throws -> Int32 {
        return try await self.read(from: device) { bridge in
            try self.frontmostApplication(through: bridge).application.pid
        }
    }

    private static func read<Value: Sendable>(
        from device: SimDevice,
        _ body: @escaping @Sendable (AccessibilityBridge) throws -> Value
    ) async throws -> Value {
        // The translator gets no elements unless a simulator host is running, even for a booted device
        guard self.simulatorHosts.contains(where: {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }) else {
            throw ClientError.noSimulator(
                "Neither Simulator.app nor Device Hub is running, which reading the screen needs",
                hint: "Open Simulator.app with `open -a Simulator`, or Device Hub from Xcode 27 with "
                    + "`open -b com.apple.dt.Devices`, and try again")
        }

        try CoreSimulator.load("/System/Library/PrivateFrameworks/AccessibilityPlatformTranslation.framework/"
                               + "AccessibilityPlatformTranslation")
        let bridge = AccessibilityBridge(device: device)

        // The translator calls the bridge synchronously and the bridge waits for the device, so it runs
        // off the cooperative thread pool
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue(label: "com.lyft.hammer.simulator-accessibility").async {
                continuation.resume(with: Result { try body(bridge) })
            }
        }
    }

    /// The frontmost application, with the translator and the token to read its elements.
    private struct FrontmostApplication {
        let translator: AXPTranslator
        let application: AXPTranslationObject
        let token: String
    }

    private static func frontmostApplication(through bridge: AccessibilityBridge) throws
        -> FrontmostApplication
    {
        let translatorClass = try CoreSimulator.objcClass("AXPTranslator")
        let translator = unsafeBitCast(translatorClass, to: AXPTranslatorClass.self).sharedInstance()
        let token = UUID().uuidString
        translator.bridgeTokenDelegate = bridge
        let application = translator.frontmostApplication(displayID: 0, bridgeDelegateToken: token)
        application?.bridgeDelegateToken = token
        guard let application else {
            throw ClientError.failed(.init(error: "Unable to read the simulator's accessibility elements",
                                           code: .failed, hint: "Check the simulator has finished booting"))
        }

        return FrontmostApplication(translator: translator, application: application, token: token)
    }

    private static func applicationElements(through bridge: AccessibilityBridge, screenSize: CGSize) throws
        -> [SystemElement]
    {
        let frontmostApplication = try self.frontmostApplication(through: bridge)
        let (translator, application) = (frontmostApplication.translator, frontmostApplication.application)
        let token = frontmostApplication.token
        guard let root = translator.macPlatformElement(from: application) else {
            throw ClientError.failed(.init(error: "Unable to read the simulator's accessibility elements",
                                           code: .failed, hint: "Check the simulator has finished booting"))
        }

        var frontmost = self.element(root, token: token)
        frontmost.pid = application.pid
        let focused = self.firstElementForFocus(of: application, through: bridge)?.pid
        let pids = self.overlayPids(frontmost: application.pid, focused: focused,
                                    frontmostIsEmpty: frontmost.children.isEmpty, screenSize: screenSize) {
            translator.object(at: $0, displayID: 0, bridgeDelegateToken: token)?.pid
        }
        let others = pids.compactMap { pid -> SystemElement? in
            guard let other = translator.translationApplicationObject(pid: pid) else {
                return nil
            }

            other.bridgeDelegateToken = token
            return translator.macPlatformElement(from: other).map {
                var element = self.element($0, token: token)
                element.pid = pid
                return element
            }
        }

        return [frontmost] + others
    }

    /// Finds the apps drawn over the frontmost one, such as the view service that shows the Save Password
    /// sheet, which the frontmost app hides its elements under.
    ///
    /// - parameter frontmost: The frontmost app's pid.
    /// - parameter focused: The pid of the element VoiceOver focuses first.
    /// - parameter frontmostIsEmpty: Whether the frontmost app shows no elements.
    /// - parameter screenSize: The screen's size in points.
    /// - parameter hitTest: The pid of the element at a point.
    ///
    /// - returns: The pids of the other apps, in the order they were found.
    static func overlayPids(frontmost: Int32, focused: Int32?, frontmostIsEmpty: Bool,
                            screenSize: CGSize, hitTest: (CGPoint) -> Int32?) -> [Int32]
    {
        if let focused, focused != frontmost {
            return [focused]
        }

        guard frontmostIsEmpty else {
            return []
        }

        // VoiceOver's first element can stay in the frontmost app, as under the photo picker, so an app with
        // no elements is hit tested to find what covers it
        var pids: [Int32] = []
        let deadline = Date() + self.hitTestDuration
        for point in self.hitTestPoints(in: screenSize) where Date() < deadline {
            if let pid = hitTest(point), pid != frontmost, !pids.contains(pid) {
                pids.append(pid)
            }
        }

        return pids
    }

    /// The element VoiceOver focuses first in an application, which can be in another app.
    private static func firstElementForFocus(of application: AXPTranslationObject,
                                             through bridge: AccessibilityBridge) -> AXPTranslationObject?
    {
        guard let attribute = self.firstElementForFocusAttribute,
              let requestClass = try? CoreSimulator.objcClass("AXPTranslatorRequest"),
              let translationClass = NSClassFromString("AXPTranslationObject")
        else {
            return nil
        }

        let requestFactory = unsafeBitCast(requestClass, to: AXPTranslatorRequestClass.self)
        let request = requestFactory.request(with: application)
        request.requestType = self.attributeRequestType
        request.attributeType = attribute
        guard let response = bridge.send(request),
              let result = unsafeBitCast(response, to: AXPTranslatorResponse.self).resultData,
              result.isKind(of: translationClass)
        else {
            return nil
        }

        return unsafeBitCast(result, to: AXPTranslationObject.self)
    }

    /// The centers of the cells of the hit test grid, from the top left.
    static func hitTestPoints(in screenSize: CGSize) -> [CGPoint] {
        return (0..<self.hitTestRows).flatMap { row in
            (0..<self.hitTestColumns).map { column in
                CGPoint(x: screenSize.width * (CGFloat(column) + 0.5) / CGFloat(self.hitTestColumns),
                        y: screenSize.height * (CGFloat(row) + 0.5) / CGFloat(self.hitTestRows))
            }
        }
    }

    private static func element(_ element: AXPMacPlatformElement, token: String) -> SystemElement {
        element.translation.bridgeDelegateToken = token
        let children = (element.accessibilityChildren ?? []).map {
            self.element(unsafeBitCast($0, to: AXPMacPlatformElement.self), token: token)
        }

        return SystemElement(role: element.accessibilityRole ?? "",
                             identifier: element.accessibilityIdentifier, label: element.accessibilityLabel,
                             value: element.accessibilityValue.map { "\($0)" },
                             frame: element.accessibilityFrame, children: children,
                             enabled: element.accessibilityEnabled, selected: element.accessibilitySelected,
                             actions: (element.accessibilityCustomActions ?? []).compactMap(Self.actionName))
    }

    /// The name of a custom action, or nil when the object has none.
    private static func actionName(_ action: AnyObject) -> String? {
        guard let object = action as? NSObject, object.responds(to: NSSelectorFromString("name")) else {
            return nil
        }

        return object.value(forKey: "name") as? String
    }
}

/// Answers the translator's requests by sending them to the device.
private final class AccessibilityBridge: NSObject, @unchecked Sendable {
    private let device: SimDevice
    private let queue = DispatchQueue(label: "com.lyft.hammer.simulator-accessibility-requests")

    /// The client type of UI automation, which idb also sends: the device then answers with the app's whole
    /// hierarchy, its windows and containers included, rather than the flat list it gives VoiceOver.
    private static let automationClientType = 2

    init(device: SimDevice) {
        self.device = device
    }

    @objc(accessibilityTranslationDelegateBridgeCallbackWithToken:)
    func callback(token: String) -> Any {
        let callback: @convention(block) (AnyObject) -> AnyObject? = { request in
            return self.send(request) ?? Self.emptyResponse
        }

        return callback
    }

    /// Sends a request to the device and waits for its response.
    ///
    /// - parameter request: An `AXPTranslatorRequest`.
    ///
    /// - returns: The `AXPTranslatorResponse`, or nil if the device does not answer in time.
    func send(_ request: AnyObject) -> AnyObject? {
        let response = ResponseBox()
        let done = DispatchSemaphore(value: 0)
        if request.responds(to: NSSelectorFromString("setClientType:")) {
            unsafeBitCast(request, to: AXPTranslatorRequest.self).clientType = Self.automationClientType
        }

        self.device.sendAccessibilityRequest(request, completionQueue: self.queue) { result in
            response.value = result
            done.signal()
        }

        _ = done.wait(timeout: .now() + 5)
        return response.value
    }

    /// What the translator expects when the device does not answer.
    private static var emptyResponse: AnyObject? {
        let responseClass = NSClassFromString("AXPTranslatorResponse") as AnyObject
        return responseClass.perform(NSSelectorFromString("emptyResponse"))?.takeUnretainedValue()
    }

    @objc(accessibilityTranslationConvertPlatformFrameToSystem:withToken:)
    func convert(frame: CGRect, token: String) -> CGRect {
        return frame
    }

    @objc(accessibilityTranslationRootParentWithToken:)
    func rootParent(token: String) -> Any? {
        return nil
    }
}

private final class ResponseBox: @unchecked Sendable {
    var value: AnyObject?
}
#endif
