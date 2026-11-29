import Foundation

/// What a call into a source is made for and under whose authority. The host decides it; a source never sees it.
public struct NetworkOperationContext: Hashable, Sendable {
    public enum Purpose: Hashable, Sendable {
        case foregroundReading
        case prefetch
        case coverImage
        case seriesMetadata
        case interactiveSearch
        case sourceSetup
        case manualCatalogRefresh
        case automaticLibraryUpdate
        case manualBulkDownload
        case automaticBulkDownload
        case trackerWrite
    }

    public var purpose: Purpose
    public var sourceID: String
    /// The source's settings and account at the time the operation began.
    public var authorizationScope: UUID
    /// Shared by every call of one operation.
    public var operationID: UUID
    public var batchID: UUID?
    /// The network policy in force when the context was made.
    public var policyRevision: UInt64
    /// This one call.
    public var generation: UUID
    /// The user's consent, for this batch only.
    public var scopedGrant: UUID?

    public init(
        purpose: Purpose,
        sourceID: String,
        authorizationScope: UUID,
        operationID: UUID,
        batchID: UUID? = nil,
        policyRevision: UInt64,
        generation: UUID,
        scopedGrant: UUID? = nil
    ) {
        self.purpose = purpose
        self.sourceID = sourceID
        self.authorizationScope = authorizationScope
        self.operationID = operationID
        self.batchID = batchID
        self.policyRevision = policyRevision
        self.generation = generation
        self.scopedGrant = scopedGrant
    }
}

/// Why the host refused a request.
public enum HostNetworkPolicyOutcome: Error, Hashable, Sendable {
    /// The request may be made later.
    case deferred(Deferral)
    /// It needs the user, who isn't there.
    case foregroundPermissionRequired
    /// The user ruled it out.
    case hardUserBlocked
    /// The source's settings or account are no longer the ones it was made for.
    case sourceAuthorizationFailure

    public enum Deferral: Hashable, Sendable {
        case offline
        case unknownPath
        case expensivePath
        case constrainedPath
        case policyChanged
    }
}

// MARK: - What the host does for a source

/// Sends a source's HTTP requests.
public protocol NetModule: Sendable {
    func fetch(request: NetRequest, context: NetworkOperationContext) async throws -> NetResponse
}

public struct NetRequest: Codable, Hashable, Sendable {
    public var url: String
    public var method: String
    public var headers: [String: String]
    public var body: [UInt8]?

    public init(url: String, method: String, headers: [String: String], body: [UInt8]?) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
    }
}

public struct NetResponse: Hashable, Sendable {
    public var status: Int32
    public var headers: [String: String]
    public var body: [UInt8]

    public init(status: Int32, headers: [String: String], body: [UInt8]) {
        self.status = status
        self.headers = headers
        self.body = body
    }
}

/// Loads web pages for a source and runs its scripts in them.
public protocol WebviewModule: Sendable {
    func loadUrl(request: WebviewRequest, context: NetworkOperationContext) async throws -> WebviewResponse
    func executeJs(script: String, context: NetworkOperationContext) async throws -> String
}

public struct WebviewRequest: Codable, Hashable, Sendable {
    public var url: String
    /// Run once the page has loaded.
    public var script: String?

    public init(url: String, script: String?) {
        self.url = url
        self.script = script
    }
}

public struct WebviewResponse: Hashable, Sendable {
    public var url: String
    public var html: String

    public init(url: String, html: String) {
        self.url = url
        self.html = html
    }
}

/// Takes a source's console output.
public protocol StdModule: Sendable {
    func print(message: String) async
}

/// Keeps a source's settings.
public protocol DefaultsModule: Sendable {
    func get(key: String) async -> String?
    func set(key: String, value: String) async
    /// Keeps a credential, apart from ordinary settings.
    func setSecret(key: String, value: String) async
    func remove(key: String) async
}
