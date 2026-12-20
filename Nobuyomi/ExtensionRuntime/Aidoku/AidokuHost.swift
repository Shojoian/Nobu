import CoreGraphics
import Foundation
import JavaScriptCore
import SwiftSoup

/// Reads and writes a source's memory (AidokuSource gives the host its WebAssembly memory).
nonisolated protocol AidokuMemory: AnyObject {
    func read(_ pointer: Int32, _ count: Int32) -> [UInt8]?
    func write(_ bytes: [UInt8], at pointer: Int32) -> Bool
}

/// The functions an Aidoku source calls (aidoku-rs's `imports`): data it reads by reference,
/// settings, web requests and HTML. Every value a source holds is a positive reference into
/// `items`; a negative answer is an error code from aidoku-rs's error enums.
///
/// Only used on its source's thread. JavaScript and hidden web views are in AidokuJavaScript.swift,
/// and the canvas a source draws pages on (to put cut-up pages back together) in AidokuCanvas.swift.
nonisolated final class AidokuHost: @unchecked Sendable {
    nonisolated enum Item {
        case bytes([UInt8])
        case request(Request)
        case element(Element)
        case elements(Elements)
        case node(Node)
        case nodes([Node])
        case javascript(JSContext)
        case webView(AidokuWebView)
        case image(CGImage)
        case canvas(AidokuCanvas)
        case font(CGFloat)
    }

    nonisolated final class Request {
        var method = "GET"
        var url: URL?
        var headers: [String: String] = [:]
        var body: Data?
        var timeout: Double?
        var response: Response?
    }

    nonisolated struct Response {
        let url: URL?
        let status: Int
        /// Header names in lowercase.
        let headers: [String: String]
        let data: Data
    }

    /// An answer for the source: nothing, an integer of the import's type, or a float.
    nonisolated enum Answer {
        case none
        case int(Int64)
        case float(Double)
    }

    weak var memory: AidokuMemory?
    let sourceID: String
    let defaults: AidokuDefaults
    var userAgent: String
    /// The address of the last request a Cloudflare check stopped, during the current call.
    var challenge: URL?

    private var items: [Int32: Item] = [:]
    private var nextID: Int32 = 1
    private let session: URLSession
    private var rateLimit: (permits: Int, period: TimeInterval)?
    private var sentAt: [Date] = []

    init(sourceID: String, defaults: AidokuDefaults, userAgent: String, session: URLSession) {
        self.sourceID = sourceID
        self.defaults = defaults
        self.userAgent = userAgent
        self.session = session
    }

    // MARK: - References

    func store(_ item: Item) -> Int32 {
        let id = nextID
        items[id] = item
        nextID = nextID == Int32.max ? 1 : nextID + 1
        return id
    }

    func store(_ string: String) -> Int32 {
        store(.bytes(Array(string.utf8)))
    }

    func item(_ id: Int32) -> Item? { items[id] }

    func remove(_ id: Int32) {
        items.removeValue(forKey: id)
    }

    /// Drops every reference: called after each call, as a source keeps none between calls.
    func reset() {
        items.removeAll(keepingCapacity: true)
        nextID = 1
    }

    func request(_ id: Int32) -> Request? {
        if case let .request(request) = items[id] { return request }
        return nil
    }

    func string(_ pointer: Int32, _ count: Int32) -> String? {
        memory?.read(pointer, count).flatMap { String(bytes: $0, encoding: .utf8) }
    }

    // MARK: - Calls

    /// Runs the import `module`.`name` with the source's arguments.
    func call(_ module: String, _ name: String, _ args: [Double]) -> Answer {
        func int(_ index: Int) -> Int32 {
            guard index < args.count, args[index].isFinite, abs(args[index]) < 9e18 else { return 0 }
            return Int32(truncatingIfNeeded: Int64(args[index]))
        }
        switch module {
        case "env": return env(name, int)
        case "std": return std(name, int)
        case "defaults": return defaultsCall(name, int)
        case "net": return net(name, int, args)
        case "html": return html(name, int)
        case "js": return javascript(name, int)
        case "canvas": return canvas(name, int, args)
        default:
            return .int(-1)
        }
    }

    private func env(_ name: String, _ int: (Int) -> Int32) -> Answer {
        switch name {
        case "print":
            if let text = string(int(0), int(1)) {
                AppLogger.plugin.debug("Aidoku \(self.sourceID, privacy: .public): \(text, privacy: .public)")
            }
        case "abort":
            AppLogger.plugin.error("The Aidoku source \(self.sourceID, privacy: .public) stopped with an error.")
        case "sleep":
            Thread.sleep(forTimeInterval: TimeInterval(max(0, min(int(0), 30))))
        default:
            break // send_partial_result: results arrive whole at the end of the call.
        }
        return .none
    }

    private func std(_ name: String, _ int: (Int) -> Int32) -> Answer {
        switch name {
        case "destroy":
            remove(int(0))
            return .none
        case "buffer_len":
            guard case let .bytes(bytes) = items[int(0)] else { return .int(-1) }
            return .int(Int64(bytes.count))
        case "read_buffer":
            guard case let .bytes(bytes) = items[int(0)] else { return .int(-1) }
            let count = Int(int(2))
            guard count >= 0, count <= bytes.count else { return .int(-3) }
            return .int(memory?.write(Array(bytes.prefix(count)), at: int(1)) == true ? 0 : -3)
        case "current_date":
            return .float(Date().timeIntervalSince1970.rounded(.down))
        case "utc_offset":
            return .int(Int64(-TimeZone.current.secondsFromGMT()))
        case "parse_date":
            guard let text = string(int(0), int(1)), let format = string(int(2), int(3)) else { return .float(-4) }
            let locale = string(int(4), int(5)) ?? ""
            let zone = string(int(6), int(7)) ?? ""
            return .float(Self.parseDate(text, format: format, locale: locale, timeZone: zone) ?? -5)
        default:
            return .int(-1)
        }
    }

    static func parseDate(_ text: String, format: String, locale: String, timeZone: String) -> Double? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale.isEmpty ? "en_US_POSIX" : locale)
        if timeZone == "current" {
            formatter.timeZone = TimeZone.current
        } else {
            formatter.timeZone = TimeZone(identifier: timeZone) ?? .gmt
        }
        formatter.dateFormat = format
        return formatter.date(from: text.trimmingCharacters(in: .whitespacesAndNewlines))?.timeIntervalSince1970
    }

    // MARK: - Settings

    private func defaultsCall(_ name: String, _ int: (Int) -> Int32) -> Answer {
        guard let key = string(int(0), int(1)) else { return .int(-1) }
        switch name {
        case "get":
            guard let value = defaults.value(key) else { return .int(-2) }
            return .int(Int64(store(.bytes(value))))
        case "set":
            let kind = int(2)
            // 6 is null: the setting goes back to its default.
            if kind == 6 {
                defaults.set(key, nil)
                return .int(0)
            }
            guard let value = encodedValue(at: int(3)) else { return .int(-4) }
            defaults.set(key, value)
            return .int(0)
        default:
            return .int(-1)
        }
    }

    /// A value a source encoded for the host: its length (with this 8-byte header), its capacity,
    /// then the postcard bytes.
    func encodedValue(at pointer: Int32) -> [UInt8]? {
        guard let header = memory?.read(pointer, 8), header.count == 8 else { return nil }
        let length = Self.int32(header, at: 0)
        guard length >= 8 else { return nil }
        return memory?.read(pointer &+ 8, length - 8)
    }

    // MARK: - Web requests

    private static let methods = ["GET", "POST", "PUT", "HEAD", "DELETE", "PATCH", "OPTIONS", "CONNECT", "TRACE"]

    private func net(_ name: String, _ int: (Int) -> Int32, _ args: [Double]) -> Answer {
        let id = int(0)
        switch name {
        case "init":
            let index = Int(id)
            guard Self.methods.indices.contains(index) else { return .int(-3) }
            let request = Request()
            request.method = Self.methods[index]
            return .int(Int64(store(.request(request))))
        case "set_rate_limit":
            let units: [TimeInterval] = [1, 60, 3600]
            let unit = units.indices.contains(Int(int(2))) ? units[Int(int(2))] : 1
            if int(0) > 0, int(1) > 0 { rateLimit = (Int(int(0)), TimeInterval(int(1)) * unit) }
            return .none
        case "send_all":
            return .int(sendAll(at: int(0), count: Int(int(1))))
        default:
            break
        }
        guard let request = self.request(id) else { return .int(-1) }
        switch name {
        case "set_url":
            guard let text = string(int(1), int(2)) else { return .int(-2) }
            guard let url = URL(string: text.trimmingCharacters(in: .whitespaces)), url.scheme != nil else { return .int(-4) }
            request.url = url
            return .int(0)
        case "set_header":
            guard let key = string(int(1), int(2)), let value = string(int(3), int(4)) else { return .int(-2) }
            request.headers[key] = value
            return .int(0)
        case "set_body":
            request.body = Data(memory?.read(int(1), int(2)) ?? [])
            return .int(0)
        case "set_timeout":
            request.timeout = args.count > 1 ? args[1] : nil
            return .int(0)
        case "send":
            return .int(send(request))
        default:
            return response(name, request, int)
        }
    }

    private func response(_ name: String, _ request: Request, _ int: (Int) -> Int32) -> Answer {
        guard let response = request.response else { return .int(-8) }
        switch name {
        case "data_len":
            return .int(Int64(response.data.count))
        case "read_data":
            let count = Int(int(2))
            guard count >= 0, count <= response.data.count else { return .int(-11) }
            return .int(memory?.write(Array(response.data.prefix(count)), at: int(1)) == true ? 0 : -11)
        case "get_status_code":
            return .int(Int64(response.status))
        case "get_url":
            guard let url = response.url ?? request.url else { return .int(-9) }
            return .int(Int64(store(url.absoluteString)))
        case "get_header":
            guard let key = string(int(1), int(2)) else { return .int(-2) }
            guard let value = response.headers[key.lowercased()] else { return .int(-7) }
            return .int(Int64(store(value)))
        case "html":
            let text = String(bytes: response.data, encoding: .utf8)
                ?? String(bytes: response.data, encoding: .isoLatin1) ?? ""
            let base = (response.url ?? request.url)?.absoluteString ?? ""
            guard let document = try? SwiftSoup.parse(text, base) else { return .int(-5) }
            return .int(Int64(store(.element(document))))
        default:
            // get_image: pictures for drawing aren't available here.
            return .int(-12)
        }
    }

    func urlRequest(_ request: Request) -> URLRequest? {
        guard let url = request.url else { return nil }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body
        urlRequest.timeoutInterval = request.timeout.map { max(1, $0) } ?? 60
        for (name, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: name) }
        if urlRequest.value(forHTTPHeaderField: "User-Agent") == nil {
            urlRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        }
        return urlRequest
    }

    /// Waits while the source's own rate limit is used up.
    private func waitForRateLimit() {
        guard let rateLimit else { return }
        let now = Date()
        sentAt.removeAll { now.timeIntervalSince($0) >= rateLimit.period }
        if sentAt.count >= rateLimit.permits, let oldest = sentAt.first {
            let wait = rateLimit.period - now.timeIntervalSince(oldest)
            if wait > 0 { Thread.sleep(forTimeInterval: min(wait, 30)) }
            sentAt.removeFirst()
        }
        sentAt.append(Date())
    }

    /// Sends a request and waits for its answer (the source waits for it too).
    private func send(_ request: Request) -> Int64 {
        guard let urlRequest = self.urlRequest(request) else { return -4 }
        waitForRateLimit()
        guard let response = Self.load(urlRequest, session: session) else { return -10 }
        record(response, for: request)
        return 0
    }

    /// Sends several requests at once and writes each one's result over its reference.
    private func sendAll(at pointer: Int32, count: Int) -> Int64 {
        guard count > 0 else { return 0 }
        guard count <= 1024, let bytes = memory?.read(pointer, Int32(count * 4)), bytes.count == count * 4 else { return -1 }
        let ids = (0..<count).map { Self.int32(bytes, at: $0 * 4) }
        let requests = ids.map { self.request($0) }
        let prepared = requests.map { request in request.flatMap { self.urlRequest($0) } }
        for _ in prepared.compactMap({ $0 }) { waitForRateLimit() }
        let results = AidokuResults(count: count)
        let group = DispatchGroup()
        for (index, urlRequest) in prepared.enumerated() {
            guard let urlRequest else { continue }
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async { [session = self.session] in
                results.set(index, Self.load(urlRequest, session: session))
                group.leave()
            }
        }
        group.wait()
        var codes: [Int32] = []
        for index in 0..<count {
            if let request = requests[index], let response = results.get(index) {
                record(response, for: request)
                codes.append(0)
            } else {
                codes.append(requests[index] == nil ? -1 : -10)
            }
        }
        var out: [UInt8] = []
        for code in codes { out.append(contentsOf: Self.bytes(code)) }
        _ = memory?.write(out, at: pointer)
        return codes.allSatisfy { $0 == 0 } ? 0 : -10
    }

    /// A little-endian 32-bit integer, as WebAssembly keeps them.
    static func int32(_ bytes: [UInt8], at offset: Int) -> Int32 {
        var bits: UInt32 = 0
        for index in 0..<4 { bits |= UInt32(bytes[offset + index]) << UInt32(8 * index) }
        return Int32(bitPattern: bits)
    }

    static func bytes(_ value: Int32) -> [UInt8] {
        let bits = UInt32(bitPattern: value)
        return (0..<4).map { UInt8(truncatingIfNeeded: bits >> UInt32(8 * $0)) }
    }

    private func record(_ response: Response, for request: Request) {
        request.response = response
        if Self.isChallenge(response) { challenge = request.url }
    }

    /// A Cloudflare check: an error page from Cloudflare that asks for a browser.
    static func isChallenge(_ response: Response) -> Bool {
        guard response.status == 403 || response.status == 503 || response.status == 429 else { return false }
        if response.headers["cf-mitigated"] == "challenge" { return true }
        guard response.headers["server"]?.lowercased().contains("cloudflare") == true else { return false }
        let body = String(bytes: response.data.prefix(4096), encoding: .utf8) ?? ""
        return body.contains("challenge-platform") || body.contains("Just a moment") || body.contains("cf-browser-verification")
    }

    static func load(_ request: URLRequest, session: URLSession) -> Response? {
        let done = DispatchSemaphore(value: 0)
        let answer = AidokuResults(count: 1)
        let task = session.dataTask(with: request) { data, response, _ in
            if let http = response as? HTTPURLResponse {
                var headers: [String: String] = [:]
                for (key, value) in http.allHeaderFields {
                    if let key = key as? String { headers[key.lowercased()] = "\(value)" }
                }
                answer.set(0, Response(url: http.url, status: http.statusCode, headers: headers, data: data ?? Data()))
            }
            done.signal()
        }
        task.resume()
        done.wait()
        return answer.get(0)
    }

    // MARK: - HTML

    private func html(_ name: String, _ int: (Int) -> Int32) -> Answer {
        switch name {
        case "parse", "parse_fragment":
            guard let text = string(int(0), int(1)) else { return .int(-2) }
            let base = string(int(2), int(3)) ?? ""
            let document: Document?
            if name == "parse" {
                document = try? SwiftSoup.parse(text, base)
            } else {
                document = try? SwiftSoup.parseBodyFragment(text, base)
            }
            guard let document else { return .int(-3) }
            return .int(Int64(store(.element(document))))
        case "escape":
            guard let text = string(int(0), int(1)) else { return .int(-2) }
            return .int(Int64(store(Entities.escape(text))))
        case "unescape":
            guard let text = string(int(0), int(1)) else { return .int(-2) }
            return .int(Int64(store((try? Entities.unescape(text)) ?? text)))
        default:
            break
        }
        guard let item = items[int(0)] else { return .int(-1) }
        if let answer = query(name, item, int) { return answer }
        if let answer = navigate(name, item, int) { return answer }
        if let answer = read(name, item, int) { return answer }
        if let answer = change(name, item, int) { return answer }
        return .int(-1)
    }

    private func answer(_ text: String?) -> Answer {
        guard let text else { return .int(-5) }
        return .int(Int64(store(text)))
    }

    private func answer(_ element: Element?) -> Answer {
        guard let element else { return .int(-5) }
        return .int(Int64(store(.element(element))))
    }

    private func answer(_ elements: Elements) -> Answer {
        .int(Int64(store(.elements(elements))))
    }

    private func node(_ item: Item) -> Node? {
        switch item {
        case let .element(element): return element
        case let .node(node): return node
        default: return nil
        }
    }

    /// Selecting, counting and picking from lists.
    private func query(_ name: String, _ item: Item, _ int: (Int) -> Int32) -> Answer? {
        switch name {
        case "select", "select_first":
            guard let selector = string(int(1), int(2)) else { return .int(-2) }
            let found: Elements
            do {
                switch item {
                case let .element(element): found = try element.select(selector)
                case let .elements(elements): found = try elements.select(selector)
                default: return .int(-1)
                }
            } catch {
                return .int(-4)
            }
            return name == "select" ? answer(found) : answer(found.first())
        case "size":
            switch item {
            case let .elements(elements): return .int(Int64(elements.size()))
            case let .nodes(nodes): return .int(Int64(nodes.count))
            default: return .int(-1)
            }
        case "first", "last":
            guard case let .elements(elements) = item else { return .int(-1) }
            let element = name == "first" ? elements.first() : elements.last()
            return element.map { answer($0) } ?? .int(-1)
        case "get":
            let index = Int(int(1))
            switch item {
            case let .elements(elements):
                guard index >= 0, index < elements.size() else { return .int(-1) }
                return answer(elements.get(index))
            case let .nodes(nodes):
                guard nodes.indices.contains(index) else { return .int(-1) }
                return .int(Int64(store(.node(nodes[index]))))
            default:
                return .int(-1)
            }
        case "kind":
            switch item {
            case let .element(element): return .int(element is Document ? 7 : 5)
            case .elements: return .int(6)
            case let .node(node):
                if node is Document { return .int(7) }
                if node is Element { return .int(5) }
                if node is TextNode { return .int(2) }
                if node is Comment { return .int(4) }
                return .int(1)
            default: return .int(0)
            }
        default:
            return nil
        }
    }

    /// Moving around the tree.
    private func navigate(_ name: String, _ item: Item, _ int: (Int) -> Int32) -> Answer? {
        switch name {
        case "children":
            guard case let .element(element) = item else { return .int(-1) }
            return answer(element.children())
        case "child_nodes":
            guard let node = self.node(item) else { return .int(-1) }
            return .int(Int64(store(.nodes(node.getChildNodes()))))
        case "parent":
            if case let .element(element) = item { return answer(element.parent()) }
            guard let parent = node(item)?.parent() else { return .int(-5) }
            return .int(Int64(store(.node(parent))))
        case "siblings":
            if case let .element(element) = item { return answer(element.siblingElements()) }
            guard let node = self.node(item) else { return .int(-1) }
            return .int(Int64(store(.nodes(node.siblingNodes()))))
        case "next", "previous":
            if case let .element(element) = item {
                let sibling: Element?
                if name == "next" {
                    sibling = (try? element.nextElementSibling()) ?? nil
                } else {
                    sibling = (try? element.previousElementSibling()) ?? nil
                }
                return answer(sibling)
            }
            guard let sibling = name == "next" ? node(item)?.nextSibling() : node(item)?.previousSibling() else { return .int(-5) }
            return .int(Int64(store(.node(sibling))))
        default:
            return nil
        }
    }

    /// Reading text, attributes and markup.
    private func read(_ name: String, _ item: Item, _ int: (Int) -> Int32) -> Answer? {
        switch name {
        case "attr":
            guard let key = string(int(1), int(2)) else { return .int(-2) }
            switch item {
            case let .element(element): return answer(Self.attribute(key, of: element))
            case let .elements(elements): return answer(elements.array().lazy.compactMap { Self.attribute(key, of: $0) }.first)
            default: return .int(-1)
            }
        case "has_attr":
            guard let key = string(int(1), int(2)), case let .element(element) = item else { return .int(0) }
            return .int(Self.attribute(key, of: element) == nil ? 0 : 1)
        case "text", "untrimmed_text":
            let trimmed = name == "text"
            switch item {
            case let .element(element): return answer(try? element.text(trimAndNormaliseWhitespace: trimmed))
            case let .elements(elements): return answer(try? elements.text(trimAndNormaliseWhitespace: trimmed))
            case let .node(node):
                if let text = node as? TextNode { return answer(trimmed ? text.text().trimmingCharacters(in: .whitespacesAndNewlines) : text.text()) }
                if let element = node as? Element { return answer(try? element.text(trimAndNormaliseWhitespace: trimmed)) }
                return answer(try? node.outerHtml())
            default: return .int(-1)
            }
        case "own_text":
            guard case let .element(element) = item else { return .int(-1) }
            return answer(element.ownText())
        case "data":
            if case let .element(element) = item { return answer(element.data()) }
            if case let .node(node) = item, let data = node as? DataNode { return answer(data.getWholeData()) }
            return .int(-1)
        case "html":
            switch item {
            case let .element(element): return answer(try? element.html())
            case let .elements(elements): return answer(try? elements.html())
            default: return .int(-1)
            }
        case "outer_html":
            switch item {
            case let .elements(elements): return answer(try? elements.outerHtml())
            default: return answer(try? node(item)?.outerHtml())
            }
        case "base_uri":
            return answer(node(item)?.getBaseUri())
        case "id":
            guard case let .element(element) = item else { return .int(-1) }
            return answer(element.id())
        case "tag_name":
            guard case let .element(element) = item else { return .int(-1) }
            return answer(element.tagName())
        case "class_name":
            guard case let .element(element) = item else { return .int(-1) }
            return answer(try? element.className())
        case "has_class":
            guard let className = string(int(1), int(2)), case let .element(element) = item else { return .int(0) }
            return .int(element.hasClass(className) ? 1 : 0)
        default:
            return nil
        }
    }

    /// An attribute, with `abs:` in front of its name for the address made absolute.
    static func attribute(_ key: String, of element: Element) -> String? {
        let absolute = key.lowercased().hasPrefix("abs:")
        let name = absolute ? String(key.dropFirst(4)) : key
        guard !name.isEmpty, element.hasAttr(name), let value = try? element.attr(name) else { return nil }
        guard absolute else { return value }
        if let url = URL(string: value), url.scheme != nil { return value }
        if let resolved = try? element.absUrl(name), !resolved.isEmpty { return resolved }
        return URL(string: value, relativeTo: URL(string: element.getBaseUri()))?.absoluteString ?? value
    }

    /// Changing the tree (sources clean up a page before reading it).
    private func change(_ name: String, _ item: Item, _ int: (Int) -> Int32) -> Answer? {
        let text = string(int(1), int(2)) ?? ""
        do {
            switch (name, item) {
            case let ("set_text", .element(element)): _ = try element.text(text)
            case let ("set_html", .element(element)): _ = try element.html(text)
            case let ("prepend", .element(element)): _ = try element.prepend(text)
            case let ("append", .element(element)): _ = try element.append(text)
            case let ("add_class", .element(element)): _ = try element.addClass(text)
            case let ("remove_class", .element(element)): _ = try element.removeClass(text)
            case let ("remove_attr", .element(element)): _ = try element.removeAttr(text)
            case let ("set_attr", .element(element)): _ = try element.attr(text, string(int(3), int(4)) ?? "")
            case let ("remove", .element(element)): try element.remove()
            case let ("remove", .elements(elements)): _ = try elements.remove()
            case let ("remove", .node(node)): try node.remove()
            default:
                return name.hasPrefix("set_") || ["prepend", "append", "add_class", "remove_class", "remove_attr", "remove"].contains(name)
                    ? .int(-1) : nil
            }
        } catch {
            return .int(-1)
        }
        return .int(0)
    }
}

/// Answers collected from other threads.
nonisolated final class AidokuResults: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [AidokuHost.Response?]

    init(count: Int) {
        values = Array(repeating: nil, count: count)
    }

    func set(_ index: Int, _ value: AidokuHost.Response?) {
        lock.lock()
        values[index] = value
        lock.unlock()
    }

    func get(_ index: Int) -> AidokuHost.Response? {
        lock.lock()
        defer { lock.unlock() }
        return values[index]
    }
}
