#if os(macOS)
import CryptoKit
import Foundation
import HammerAgentCore
import MachO

/// The agent as a dynamic library for the simulator, which the tool loads into apps that link no agent.
enum AgentLibrary {
    /// Points the tool at another library, such as one built from a checkout with
    /// scripts/build-agent-library.sh, instead of the one built into it.
    static let environmentKey = "HAMMER_AGENT_LIBRARY"

    /// The section of the tool's binary that Release.yml puts the library in.
    private static let segment = "__HAMMER"
    private static let section = "__agent"

    /// Finds the library to load: the one `HAMMER_AGENT_LIBRARY` names, or the one built into the tool,
    /// written to the user's caches since an app can only load a file.
    ///
    /// - parameter environment: The environment to read.
    ///
    /// - throws: A `ClientError` if the library named can't be read, or the one built in can't be written.
    ///
    /// - returns: The library's path, or nil for a tool built without one.
    static func path(environment: [String: String]) throws -> String? {
        if let path = environment[self.environmentKey], !path.isEmpty {
            guard FileManager.default.isReadableFile(atPath: path) else {
                throw ClientError.failed(.init(
                    error: "\(self.environmentKey) is \(path), which can't be read", code: .failed,
                    hint: "Build the library with scripts/build-agent-library.sh"))
            }

            return path
        }

        guard let library = self.embedded() else {
            return nil
        }

        let digest = CryptoKit.SHA256.hash(data: library).prefix(8).map { String(format: "%02x", $0) }
        let directory = URL.cachesDirectory.appending(path: "com.lyft.hammer")
        let file = directory.appending(path: "HammerAgent-\(digest.joined()).dylib")
        if !FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try library.write(to: file, options: .atomic)
        }

        return file.path
    }

    private static func embedded() -> Data? {
        var size: UInt = 0
        guard let header = _dyld_get_image_header(0) else {
            return nil
        }

        let bytes = header.withMemoryRebound(to: mach_header_64.self, capacity: 1) {
            getsectiondata($0, self.segment, self.section, &size)
        }
        return bytes.map { Data(bytesNoCopy: $0, count: Int(size), deallocator: .none) }
    }
}
#endif
