import AppKit
import AuthenticationServices
import CryptoKit
import Foundation
import Security

nonisolated enum OnlineProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case gmail, outlook

    var id: Self { self }
    var name: String { self == .gmail ? "Gmail" : "Outlook" }
    var company: String { self == .gmail ? "Google" : "Microsoft" }

    /// Names the app to Google and Microsoft. It is not a secret, and there is none.
    var clientID: String {
        switch self {
        case .gmail: "537631562516-dklgv4f7mtof6f2kb2nh0ubsr822hcjm.apps.googleusercontent.com"
        case .outlook: ""
        }
    }

    /// The providers this build is registered with.
    static var available: [OnlineProvider] { allCases.filter { !$0.clientID.isEmpty } }

    /// The least that gives senders, subjects and events. It cannot change anything, or read the text of a message.
    var scope: String {
        switch self {
        case .gmail:
            "openid email https://www.googleapis.com/auth/gmail.metadata https://www.googleapis.com/auth/calendar.events.owned.readonly"
        case .outlook:
            "openid profile offline_access https://graph.microsoft.com/Mail.ReadBasic https://graph.microsoft.com/Calendars.ReadBasic"
        }
    }

    var signInPage: String {
        switch self {
        case .gmail: "https://accounts.google.com/o/oauth2/v2/auth"
        case .outlook: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize"
        }
    }

    var tokenAddress: String {
        switch self {
        case .gmail: "https://oauth2.googleapis.com/token"
        case .outlook: "https://login.microsoftonline.com/common/oauth2/v2.0/token"
        }
    }

    /// Where the user sees which apps have access, and ends it.
    var accessPage: URL {
        URL(
            string: self == .gmail
                ? "https://myaccount.google.com/connections" : "https://account.microsoft.com/privacy/app-access")!
    }

    /// What the question before a sign-out says.
    var disconnecting: String {
        "Its mail and events leave DynamicMac, and the key leaves your Keychain. "
            + (self == .gmail
                ? "Google is asked to end the access." : "Microsoft ends the access only on your account page.")
    }

    /// Only an answer of the provider counts as the end of the access.
    var stillHasAccess: String {
        self == .gmail
            ? "Google did not confirm that the access of DynamicMac has ended. Remove DynamicMac on your Google account page."
            : "To end the access at Microsoft too, remove DynamicMac on your Microsoft account page."
    }

    /// Where the browser returns to: a scheme that belongs to this app.
    func returnAddress(_ clientID: String) -> (scheme: String, address: String) {
        switch self {
        case .gmail:
            let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
            return (scheme, "\(scheme):/oauth")
        case .outlook:
            let scheme = "msauth.\(Bundle.main.bundleIdentifier ?? "io.github.sh-arman.DynamicMac")"
            return (scheme, "\(scheme)://auth")
        }
    }
}

nonisolated struct OnlineAccount: Codable, Hashable, Identifiable, Sendable {
    let provider: OnlineProvider
    let address: String

    var id: String { "\(provider.rawValue):\(address)" }

    var page: URL {
        switch provider {
        case .gmail: URL(string: "https://mail.google.com/mail/?authuser=\(address.formEncoded)")!
        case .outlook: URL(string: "https://outlook.office.com/mail/?login_hint=\(address.formEncoded)")!
        }
    }
}

nonisolated struct OnlineEvent: Equatable, Sendable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let meeting: URL?
}

nonisolated enum OnlineError: Error, Equatable {
    case cancelled, offline, signedOut, notAllowed, notSaved, unreadable
    case refused(Int)
    /// The provider named a reason of its own, such as `invalid_client`.
    case rejected(String)
    /// The key belongs to an earlier build. See `KeyOwner`.
    case updated
    /// The provider no longer knows this app.
    case unavailable
    /// The creator has not turned this service on at Google.
    case serviceOff(String)

    /// Whether a new sign-in helps.
    var needsSignIn: Bool { [.signedOut, .notAllowed, .updated].contains(self) }

    func text(_ provider: String) -> String {
        switch self {
        case .cancelled:
            "The sign-in did not finish. If \(provider) blocked it, add the account to macOS and connect Apple Mail or Apple Calendar."
        case .offline: "\(provider) could not be reached. Check the internet connection."
        case .signedOut: "\(provider) needs you to sign in again."
        case .notAllowed: "\(provider) did not get your permission for this. Connect again and tick every box there."
        case .notSaved: "The sign-in could not be saved in the Keychain."
        case .unreadable: "\(provider) sent an answer DynamicMac does not understand."
        case .refused(let status): "\(provider) refused the request (\(status))."
        case .rejected(let reason): "\(provider) refused the sign-in (\(reason))."
        case .updated: "To keep \(provider) after the update, macOS needs your password once."
        case .unavailable:
            "Signing in to \(provider) here is not available right now. Add the account to macOS and connect Apple Mail or Apple Calendar instead."
        case .serviceOff(let name): "\(name) is not turned on for DynamicMac yet. Only its creator can do that."
        }
    }
}

nonisolated struct OnlineTokens: Decodable, Equatable, Sendable {
    let access: String
    /// Lasts, and is kept in the Keychain.
    let refresh: String?
    let expires: Date
    let identity: String?

    enum CodingKeys: String, CodingKey {
        case access = "access_token"
        case refresh = "refresh_token"
        case expires = "expires_in"
        case identity = "id_token"
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        access = try values.decode(String.self, forKey: .access)
        refresh = try values.decodeIfPresent(String.self, forKey: .refresh)
        // A minute early, so it cannot run out on the way.
        expires = .now.addingTimeInterval(try values.decode(Double.self, forKey: .expires) - 60)
        identity = try values.decodeIfPresent(String.self, forKey: .identity)
    }

    /// The identity comes straight from the provider over HTTPS, so it needs no other proof.
    var address: String {
        get throws {
            nonisolated struct Identity: Decodable {
                let email: String?
                let username: String?
                enum CodingKeys: String, CodingKey {
                    case email
                    case username = "preferred_username"
                }
            }
            let parts = identity?.split(separator: ".") ?? []
            guard parts.count == 3, let data = Data(base64URL: parts[1]),
                let identity = try? JSONDecoder().decode(Identity.self, from: data),
                let address = identity.username ?? identity.email, !address.isEmpty
            else { throw OnlineError.unreadable }
            return address
        }
    }
}

// MARK: Keys

nonisolated protocol TokenVault: Sendable {
    func names() async -> [String]
    func read(_ name: String) async -> String?
    func save(_ key: String, as name: String) async -> Bool
    /// - Returns: Whether the key is gone.
    func remove(_ name: String) async -> Bool
}

/// Off the main thread, because macOS may ask the user first.
nonisolated struct Keychain: TokenVault {
    private var service: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "DynamicMac Accounts"]
    }

    private func query(_ name: String, _ more: [CFString: Any] = [:]) -> CFDictionary {
        service.merging([kSecAttrAccount: name]) { $1 }.merging(more) { $1 } as CFDictionary
    }

    /// Without the keys themselves, so macOS does not ask.
    @concurrent func names() async -> [String] {
        var result: CFTypeRef?
        let all = service.merging([kSecReturnAttributes: true, kSecMatchLimit: kSecMatchLimitAll]) { $1 }
        guard SecItemCopyMatching(all as CFDictionary, &result) == errSecSuccess else { return [] }
        return (result as? [[CFString: Any]] ?? []).compactMap { $0[kSecAttrAccount] as? String }
    }

    @concurrent func read(_ name: String) async -> String? {
        var result: CFTypeRef?
        guard SecItemCopyMatching(query(name, [kSecReturnData: true]), &result) == errSecSuccess,
            let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @concurrent func save(_ key: String, as name: String) async -> Bool {
        SecItemDelete(query(name))
        return SecItemAdd(query(name, [kSecValueData: Data(key.utf8)]), nil) == errSecSuccess
    }

    @concurrent func remove(_ name: String) async -> Bool {
        [errSecSuccess, errSecItemNotFound].contains(SecItemDelete(query(name)))
    }
}

// MARK: Requests

/// Everything DynamicMac sends to the internet, except for `VideoPicture`.
nonisolated struct OnlineClient: Sendable {
    typealias Load = @Sendable (URLRequest) async throws -> (Data, Int)

    static let hosts: Set<String> = [
        "oauth2.googleapis.com", "gmail.googleapis.com", "www.googleapis.com", "login.microsoftonline.com",
        "graph.microsoft.com",
    ]

    let provider: OnlineProvider
    var clientID: String
    let load: Load

    init(provider: OnlineProvider, clientID: String? = nil, load: @escaping Load) {
        self.provider = provider
        self.clientID = clientID ?? provider.clientID
        self.load = load
    }

    /// Keeps no cookies and no cache, and follows no redirect, which could carry a key to another server.
    static func makeSession(timeout: TimeInterval) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    static let online: Load = {
        let session = makeSession(timeout: 20)
        return { request in
            guard request.url?.scheme == "https", hosts.contains(request.url?.host() ?? "") else {
                throw OnlineError.unreadable
            }
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }()

    private nonisolated final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? { nil }
    }

    // MARK: Signing in

    func signInPage(state: String, challenge: String) -> URL? {
        URL(
            string: provider.signInPage + "?"
                + [
                    "client_id": clientID, "redirect_uri": provider.returnAddress(clientID).address,
                    "response_type": "code", "scope": provider.scope, "state": state, "code_challenge": challenge,
                    "code_challenge_method": "S256", "prompt": "select_account",
                ].formEncoded)
    }

    /// The code in the address the browser came back with. The state proves that it answers this sign-in.
    static func code(in address: URL, state: String) throws(OnlineError) -> String {
        let items = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw .unreadable }
        if let error = value("error") { throw error == "access_denied" ? .cancelled : .unreadable }
        guard let code = value("code"), !code.isEmpty else { throw .unreadable }
        return code
    }

    /// Asks with a code that cannot be right, before the browser opens. Only an app the provider does not know gets
    /// another answer than that the code is wrong.
    func checkRegistration() async throws {
        do {
            _ = try await exchange("none", verifier: "none")
        } catch OnlineError.rejected(let reason) where ["invalid_client", "deleted_client"].contains(reason) {
            throw OnlineError.unavailable
        } catch OnlineError.signedOut, OnlineError.rejected, OnlineError.refused {
            return
        }
    }

    func exchange(_ code: String, verifier: String) async throws -> OnlineTokens {
        try await token([
            "grant_type": "authorization_code", "code": code, "code_verifier": verifier,
            "redirect_uri": provider.returnAddress(clientID).address,
        ])
    }

    func renew(_ key: String) async throws -> OnlineTokens {
        try await token(["grant_type": "refresh_token", "refresh_token": key])
    }

    /// Microsoft offers no such request. There the user removes the app on the account page.
    /// - Returns: Whether the provider says that the key no longer works.
    func revoke(_ key: String) async -> Bool {
        guard provider == .gmail,
            let (data, status) = try? await load(Self.form("https://oauth2.googleapis.com/revoke", ["token": key]))
        else { return false }
        // Google calls a key invalid that has ended before.
        return status == 200 || Self.reason(data) == "invalid_token"
    }

    private static func reason(_ data: Data) -> String? {
        nonisolated struct Problem: Decodable { let error: String }
        return try? JSONDecoder().decode(Problem.self, from: data).error
    }

    private func token(_ values: [String: String]) async throws -> OnlineTokens {
        let (data, status) = try await load(
            Self.form(provider.tokenAddress, values.merging(["client_id": clientID]) { $1 }))
        if status == 200 { return try Self.decode(data) }
        switch Self.reason(data) {
        case "invalid_grant", "interaction_required": throw OnlineError.signedOut
        case let reason?: throw OnlineError.rejected(String(reason.prefix(40)))
        case nil: throw OnlineError.refused(status)
        }
    }

    private static func form(_ address: String, _ values: [String: String]) -> URLRequest {
        var request = URLRequest(url: URL(string: address)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(values.formEncoded.utf8)
        return request
    }

    // MARK: Reading

    /// The number of unread messages, the newest ones, and the newest unread ones. Messages in `known` are not asked
    /// for again.
    func inbox(_ token: OnlineTokens, of account: OnlineAccount, known: [MailDroplet.Message]) async throws -> (
        unread: Int, messages: [MailDroplet.Message]
    ) {
        switch provider {
        case .gmail: try await gmail(token, account, known)
        case .outlook: try await outlook(token, account)
        }
    }

    private static let gmail = "https://gmail.googleapis.com/gmail/v1/users/me/"
    private static let graph = "https://graph.microsoft.com/v1.0/me/mailFolders/inbox"

    /// One page of what came before the newest messages, and where the next one starts.
    func older(_ token: OnlineTokens, of account: OnlineAccount, from cursor: String?) async throws -> (
        messages: [MailDroplet.Message], next: String?
    ) {
        let size = MailDroplet.page
        switch provider {
        case .gmail:
            func list(_ cursor: String?) async throws -> GmailList {
                let place = cursor.map { "&pageToken=\($0.formEncoded)" } ?? ""
                return try await get(
                    Self.gmail + "messages?labelIds=INBOX&maxResults=\(size)\(place)&fields=messages/id,nextPageToken",
                    token, as: GmailList.self)
            }
            // The first page was read without asking where it ends.
            guard let start = try await cursor == nil ? list(nil).nextPageToken : cursor else { return ([], nil) }
            let page = try await list(start)
            var messages: [MailDroplet.Message] = []
            for item in page.messages ?? [] {
                if let message = try await gmailMessage(item.id, token, account) { messages.append(message) }
            }
            return (messages, page.nextPageToken)
        case .outlook:
            let start = cursor.flatMap(Int.init) ?? size
            let messages = try await outlookList("&$top=\(size)&$skip=\(start)", token, account)
            return (messages, messages.count == size ? String(start + size) : nil)
        }
    }

    private nonisolated struct GmailList: Decodable {
        nonisolated struct Item: Decodable { let id: String }
        let messages: [Item]?
        let nextPageToken: String?
    }

    private func gmail(
        _ token: OnlineTokens, _ account: OnlineAccount, _ known: [MailDroplet.Message]
    ) async throws -> (unread: Int, messages: [MailDroplet.Message]) {
        nonisolated struct Label: Decodable { let messagesUnread: Int? }
        func list(_ filter: String) async throws -> [String] {
            try await get(
                Self.gmail + "messages?labelIds=INBOX\(filter)&fields=messages/id", token, as: GmailList.self
            ).messages?.map(\.id) ?? []
        }
        let count = try await get(Self.gmail + "labels/INBOX?fields=messagesUnread", token, as: Label.self)
        let unread = try await list("&labelIds=UNREAD&maxResults=25")
        let latest = try await list("&maxResults=25")
        // Of the 25 latest, every unread one is also among the 25 latest unread ones.
        var messages: [MailDroplet.Message] = []
        for id in latest + unread.prefix(10).filter({ !latest.contains($0) }) {
            let page = Self.gmailPage(id, account)
            let old = known.first { $0.page == page }
            guard var message = try await old == nil ? gmailMessage(id, token, account) : old else { continue }
            message.isUnread = unread.contains(id)
            messages.append(message)
        }
        return (count.messagesUnread ?? unread.count, messages)
    }

    private static func gmailPage(_ id: String, _ account: OnlineAccount) -> URL? {
        URL(string: "\(account.page)#inbox/\(id.formEncoded)")
    }

    /// - Returns: `nil` when it was deleted since the list was made.
    private func gmailMessage(
        _ id: String, _ token: OnlineTokens, _ account: OnlineAccount
    ) async throws -> MailDroplet.Message? {
        nonisolated struct Message: Decodable {
            nonisolated struct Header: Decodable { let name: String, value: String }
            nonisolated struct Payload: Decodable { let headers: [Header]? }
            let id: String
            let internalDate: String
            let labelIds: [String]?
            let payload: Payload?
        }
        let found: Message
        do {
            found = try await get(
                Self.gmail + "messages/\(id.formEncoded)?format=metadata&metadataHeaders=From"
                    + "&metadataHeaders=Subject&metadataHeaders=Message-ID"
                    + "&fields=id,internalDate,labelIds,payload/headers", token, as: Message.self)
        } catch OnlineError.refused(404) {
            return nil
        }
        func header(_ name: String) -> String? {
            found.payload?.headers?.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
        }
        return MailDroplet.Message(
            id: Self.trimmed(header("Message-ID")) ?? found.id, subject: header("Subject") ?? "",
            sender: header("From") ?? "",
            date: Date(timeIntervalSince1970: (Double(found.internalDate) ?? 0) / 1000),
            account: account.address, page: Self.gmailPage(id, account),
            isUnread: found.labelIds?.contains("UNREAD") == true,
            isImportant: found.labelIds?.contains("IMPORTANT") == true)
    }

    private func outlook(
        _ token: OnlineTokens, _ account: OnlineAccount
    ) async throws -> (unread: Int, messages: [MailDroplet.Message]) {
        nonisolated struct Folder: Decodable { let unreadItemCount: Int }
        let folder = try await get(Self.graph + "?$select=unreadItemCount", token, as: Folder.self)
        let latest = try await outlookList("&$top=25", token, account)
        // Sorting by date needs the date in the filter too.
        let unread = try await outlookList(
            "&$top=10&$filter=" + "receivedDateTime ge 1970-01-02T00:00:00Z and isRead eq false".formEncoded, token,
            account)
        return (folder.unreadItemCount, latest + unread.filter { item in !latest.contains { $0.id == item.id } })
    }

    private func outlookList(
        _ filter: String, _ token: OnlineTokens, _ account: OnlineAccount
    ) async throws -> [MailDroplet.Message] {
        nonisolated struct List: Decodable {
            nonisolated struct Sender: Decodable {
                nonisolated struct Address: Decodable { let name: String?, address: String? }
                let emailAddress: Address?
            }
            nonisolated struct Item: Decodable {
                let id: String
                let subject: String?
                let from: Sender?
                let receivedDateTime: Date
                let internetMessageId: String?
                let webLink: String?
                let isRead: Bool?
                let importance: String?
            }
            let value: [Item]
        }
        let fields = "id,subject,from,receivedDateTime,internetMessageId,webLink,isRead,importance"
        let address = "\(Self.graph)/messages?$select=\(fields)&$orderby=receivedDateTime%20desc\(filter)"
        return try await get(address, token, as: List.self).value.map { item in
            MailDroplet.Message(
                id: Self.trimmed(item.internetMessageId) ?? item.id, subject: item.subject ?? "",
                sender: item.from?.emailAddress?.name ?? item.from?.emailAddress?.address ?? "",
                date: item.receivedDateTime, account: account.address,
                page: item.webLink.flatMap(URL.init).flatMap { $0.scheme == "https" ? $0 : nil } ?? account.page,
                isUnread: item.isRead != true, isImportant: item.importance == "high")
        }
    }

    /// The events of the main calendar between two dates. Descriptions and guests are not asked for.
    func events(_ token: OnlineTokens, in range: DateInterval) async throws -> [OnlineEvent] {
        let (start, end) = (range.start.ISO8601Format().formEncoded, range.end.ISO8601Format().formEncoded)
        switch provider {
        case .gmail: return try await googleEvents(token, start, end)
        case .outlook: return try await outlookEvents(token, start, end)
        }
    }

    private func googleEvents(_ token: OnlineTokens, _ start: String, _ end: String) async throws -> [OnlineEvent] {
        nonisolated struct List: Decodable {
            nonisolated struct Time: Decodable { let date: String?, dateTime: String? }
            nonisolated struct Entry: Decodable { let entryPointType: String?, uri: String? }
            nonisolated struct Conference: Decodable { let entryPoints: [Entry]? }
            nonisolated struct Item: Decodable {
                let id: String
                let eventType: String?
                let summary: String?
                let location: String?
                let hangoutLink: String?
                let conferenceData: Conference?
                let start: Time
                let end: Time
            }
            let items: [Item]?
        }
        let fields =
            "items(id,eventType,summary,location,hangoutLink,conferenceData/entryPoints(entryPointType,uri),start,end)"
        let list = try await get(
            "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&orderBy=startTime"
                + "&maxResults=250&timeMin=\(start)&timeMax=\(end)&fields=\(fields.formEncoded)", token, as: List.self)
        let reader = ISO8601DateFormatter()
        return (list.items ?? []).compactMap { item in
            func date(_ time: List.Time) -> Date? {
                time.dateTime.flatMap { reader.date(from: $0) } ?? time.date.flatMap(Self.midnight)
            }
            guard item.eventType != "workingLocation", let start = date(item.start), let end = date(item.end) else {
                return nil
            }
            let video = item.conferenceData?.entryPoints?.first { $0.entryPointType == "video" }?.uri
            return OnlineEvent(
                id: item.id, title: item.summary ?? "Untitled", start: start, end: end,
                isAllDay: item.start.dateTime == nil,
                meeting: MeetingLink.find(in: (video ?? item.hangoutLink).flatMap(URL.init), item.location))
        }
    }

    private func outlookEvents(_ token: OnlineTokens, _ start: String, _ end: String) async throws -> [OnlineEvent] {
        nonisolated struct List: Decodable {
            nonisolated struct Time: Decodable { let dateTime: String }
            nonisolated struct Place: Decodable { let displayName: String? }
            nonisolated struct Meeting: Decodable { let joinUrl: String? }
            nonisolated struct Item: Decodable {
                let id: String
                let subject: String?
                let isAllDay: Bool?
                let isCancelled: Bool?
                let location: Place?
                let onlineMeeting: Meeting?
                let start: Time
                let end: Time
            }
            let value: [Item]
        }
        let list = try await get(
            "https://graph.microsoft.com/v1.0/me/calendarView?startDateTime=\(start)&endDateTime=\(end)&$top=250"
                + "&$orderby=start/dateTime&$select=id,subject,isAllDay,isCancelled,location,onlineMeeting,start,end",
            token, as: List.self)
        let reader = ISO8601DateFormatter()
        return list.value.compactMap { item in
            let isAllDay = item.isAllDay ?? false
            // Without another wish, Microsoft answers in UTC and leaves the zone out of the time.
            func date(_ time: List.Time) -> Date? {
                isAllDay ? Self.midnight(time.dateTime) : reader.date(from: time.dateTime.prefix(19) + "Z")
            }
            guard item.isCancelled != true, let start = date(item.start), let end = date(item.end) else { return nil }
            return OnlineEvent(
                id: item.id, title: item.subject ?? "Untitled", start: start, end: end, isAllDay: isAllDay,
                meeting: MeetingLink.find(
                    in: item.onlineMeeting?.joinUrl.flatMap(URL.init), item.location?.displayName))
        }
    }

    /// An event for a whole day has no time zone: it is that day wherever this Mac is.
    private static func midnight(_ day: String) -> Date? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar(identifier: .gregorian).date(
            from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func trimmed(_ id: String?) -> String? {
        id.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    private func get<Value: Decodable>(
        _ address: String, _ token: OnlineTokens, as type: Value.Type
    ) async throws -> Value {
        guard let url = URL(string: address) else { throw OnlineError.unreadable }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token.access)", forHTTPHeaderField: "Authorization")
        let (data, status) = try await load(request)
        switch status {
        case 200: return try Self.decode(data)
        case 403: throw Self.refusal(data, from: url)
        default: throw OnlineError.refused(status)
        }
    }

    /// Google answers 403 for a missing permission, but also for a service that is off and for too many requests.
    private static func refusal(_ data: Data, from url: URL) -> OnlineError {
        let answer = String(decoding: data, as: UTF8.self)
        if answer.contains("SERVICE_DISABLED") || answer.contains("accessNotConfigured") {
            return .serviceOff(url.host() == "gmail.googleapis.com" ? "Gmail" : "Google Calendar")
        }
        return answer.contains("ateLimitExceeded") ? .refused(429) : .notAllowed
    }

    private static func decode<Value: Decodable>(_ data: Data, as type: Value.Type = Value.self) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let value = try? decoder.decode(type, from: data) else { throw OnlineError.unreadable }
        return value
    }
}

// MARK: The browser window

/// Shows the provider's page in the system's sign-in window. Only macOS and the provider see what is typed there.
final class OnlineSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func run(_ client: OnlineClient) async throws -> OnlineTokens {
        let (state, verifier) = (Self.random(), Self.random())
        guard let page = client.signInPage(state: state, challenge: Self.challenge(verifier)) else {
            throw OnlineError.unreadable
        }
        let (answers, answer) = AsyncStream.makeStream(of: Result<URL, OnlineError>.self)
        let session = ASWebAuthenticationSession(
            url: page, callbackURLScheme: client.provider.returnAddress(client.clientID).scheme
        ) { @Sendable url, error in
            let isCancelled = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
            answer.yield(url.map(Result.success) ?? .failure(isCancelled ? .cancelled : .unreadable))
            answer.finish()
        }
        session.presentationContextProvider = self
        self.session = session
        defer { self.session = nil }
        if !session.start() { answer.finish() }
        for await result in answers {
            return try await client.exchange(OnlineClient.code(in: result.get(), state: state), verifier: verifier)
        }
        throw OnlineError.unreadable
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? ASPresentationAnchor()
    }

    static func random() -> String {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }).base64URL
    }

    static func challenge(_ verifier: String) -> String { Data(SHA256.hash(data: Data(verifier.utf8))).base64URL }
}

nonisolated extension Data {
    var base64URL: String {
        base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }

    init?(base64URL text: some StringProtocol) {
        let text = String(text).replacing("-", with: "+").replacing("_", with: "/")
        self.init(base64Encoded: text + String(repeating: "=", count: (4 - text.count % 4) % 4))
    }
}

nonisolated extension String {
    /// Safe inside an address and inside a form.
    var formEncoded: String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}

nonisolated extension [String: String] {
    var formEncoded: String {
        sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.formEncoded)" }.joined(separator: "&")
    }
}
