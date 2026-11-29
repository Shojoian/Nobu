import Foundation

/// Why a call into a source failed.
public enum SourceError: Error, Hashable, Sendable {
    /// The source reported the failure itself.
    case pluginFailed(function: String, reason: String?, category: PluginErrorCategory = .other)
    /// The source stopped part-way, so its state can't be trusted.
    case crashed(String)
    /// The source sent data that can't be read.
    case malformedData(String)
    /// The source sent data that breaks the rules of the call.
    case contractViolation(function: String, detail: String)
    /// The file is no source this app runs.
    case unsupportedFormat
    /// The source needs host functions this app doesn't have.
    case requiresNewerHost(missingImports: [String])
    case unsupportedABI(version: Int, supported: ClosedRange<Int>)
    /// The app's network policy refused a request.
    case networkPolicy(HostNetworkPolicyOutcome)
    /// Something the host does for the source took too long.
    case hostCallTimedOut(HostCall)
    /// Something the host does for the source failed.
    case hostModuleError(domain: String, message: String)
    /// The source can't be loaded again while one of its calls runs.
    case reloadDuringActiveExport
    /// The source was loaded again while the call ran.
    case pluginReloaded

    public enum HostCall: Hashable, Sendable {
        case net
        case webview
    }

    /// Whether the instance that failed must not be called again.
    public var isCrash: Bool {
        if case .crashed = self { true } else { false }
    }
}

extension SourceError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .pluginFailed(let function, let reason, _):
            reason ?? "The source failed in \(function)."
        case .crashed(let detail):
            "The source stopped unexpectedly: \(detail)"
        case .malformedData(let detail):
            "The source sent data that can't be read: \(detail)"
        case .contractViolation(let function, let detail):
            "The source answered \(function) in a way that isn't allowed: \(detail)"
        case .unsupportedFormat:
            "This kind of source file isn't supported."
        case .requiresNewerHost(let missingImports):
            "The source needs functions this app doesn't have: \(missingImports.joined(separator: ", "))"
        case .unsupportedABI(let version, let supported):
            "The source is built for ABI \(version), and this app reads \(supported.lowerBound) to \(supported.upperBound)."
        case .networkPolicy:
            "The app's network settings stopped the request."
        case .hostCallTimedOut(.net):
            "The network request took too long."
        case .hostCallTimedOut(.webview):
            "The web page took too long."
        case .hostModuleError(let domain, let message):
            "\(domain): \(message)"
        case .reloadDuringActiveExport:
            "The source is still working, so it can't be loaded again yet."
        case .pluginReloaded:
            "The source was loaded again before it finished."
        }
    }
}

/// What kind of failure a source reports. The raw values are part of the report.
public enum PluginErrorCategory: Int, Codable, Hashable, Sendable {
    case other = 0
    case needsSetup = 1
    case unauthorized = 2
    case network = 3
    case server = 4
    case notFound = 5
    case unsupported = 6
    case needsLogin = 7
    case contractViolation = 8
}

/// A failure as a source reports it.
public struct PluginErrorPayload: Codable, Hashable, Sendable {
    public var category: PluginErrorCategory
    public var message: String?

    public init(category: PluginErrorCategory, message: String? = nil) {
        self.category = category
        self.message = message
    }
}
