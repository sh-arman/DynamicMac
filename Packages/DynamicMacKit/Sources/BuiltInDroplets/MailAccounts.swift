import AppKit
import AuthenticationServices
import CryptoKit
import Foundation
import Security

nonisolated enum MailProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case gmail, outlook

    var id: Self { self }
    var name: String { self == .gmail ? "Gmail" : "Outlook" }

    /// Names the app to Google and Microsoft. It is not a secret, and there is none.
    var clientID: String {
        switch self {
        case .gmail: "sample"
        case .outlook: "sample"
        }
    }

    /// The providers this build is registered with.
    static var available: [MailProvider] { allCases.filter { !$0.clientID.isEmpty } }

    /// The least that gives senders and subjects. Neither provider hands over the text of a message with it.
    var scope: String {
        switch self {
        case .gmail: "https://www.googleapis.com/auth/gmail.metadata"
        case .outlook: "openid profile offline_access https://graph.microsoft.com/Mail.ReadBasic"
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

nonisolated struct MailAccount: Codable, Hashable, Identifiable, Sendable {
    let provider: MailProvider
    let address: String

    var id: String { "\(provider.rawValue):\(address)" }

    var page: URL {
        switch provider {
        case .gmail: URL(string: "https://mail.google.com/mail/?authuser=\(address.formEncoded)")!
        case .outlook: URL(string: "https://outlook.office.com/mail/?login_hint=\(address.formEncoded)")!
        }
    }
}

nonisolated enum MailError: Error, Equatable {
    case cancelled, offline, signedOut, notSaved, unreadable
    case refused(Int)

    func text(_ provider: String) -> String {
        switch self {
        case .cancelled: "The sign-in was cancelled."
        case .offline: "\(provider) could not be reached. Check the internet connection."
        case .signedOut: "\(provider) needs you to sign in again."
        case .notSaved: "The sign-in could not be saved in the Keychain."
        case .unreadable: "\(provider) sent an answer DynamicMac does not understand."
        case .refused(let status): "\(provider) refused the request (\(status))."
        }
    }
}

nonisolated struct MailTokens: Decodable, Equatable, Sendable {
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
}

// MARK: Keys

nonisolated protocol TokenVault: Sendable {
    func read(_ account: String) async -> String?
    func save(_ key: String, for account: String) async -> Bool
    func remove(_ account: String) async
}

/// Off the main thread, because macOS may ask the user first.
nonisolated struct Keychain: TokenVault {
    private func query(_ account: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: "DynamicMac Mail", kSecAttrAccount: account,
        ]
    }

    @concurrent func read(_ account: String) async -> String? {
        var result: CFTypeRef?
        let query = query(account).merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    @concurrent func save(_ key: String, for account: String) async -> Bool {
        let value = [kSecValueData: Data(key.utf8)] as [CFString: Any]
        let status = SecItemUpdate(query(account) as CFDictionary, value as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(query(account).merging(value) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    @concurrent func remove(_ account: String) async { SecItemDelete(query(account) as CFDictionary) }
}

// MARK: Requests

/// Everything DynamicMac ever sends to the internet.
nonisolated struct MailClient: Sendable {
    typealias Load = @Sendable (URLRequest) async throws -> (Data, Int)

    static let hosts: Set<String> = [
        "oauth2.googleapis.com", "gmail.googleapis.com", "login.microsoftonline.com", "graph.microsoft.com",
    ]

    let provider: MailProvider
    var clientID: String
    let load: Load

    init(provider: MailProvider, clientID: String? = nil, load: @escaping Load) {
        self.provider = provider
        self.clientID = clientID ?? provider.clientID
        self.load = load
    }

    /// Keeps no cookies and no cache, and follows no redirect, which could carry a key to another server.
    static let online: Load = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        return { request in
            guard request.url?.scheme == "https", hosts.contains(request.url?.host() ?? "") else {
                throw MailError.unreadable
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
    static func code(in address: URL, state: String) throws(MailError) -> String {
        let items = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw .unreadable }
        if let error = value("error") { throw error == "access_denied" ? .cancelled : .unreadable }
        guard let code = value("code"), !code.isEmpty else { throw .unreadable }
        return code
    }

    func exchange(_ code: String, verifier: String) async throws -> MailTokens {
        try await token([
            "grant_type": "authorization_code", "code": code, "code_verifier": verifier,
            "redirect_uri": provider.returnAddress(clientID).address,
        ])
    }

    func renew(_ key: String) async throws -> MailTokens {
        try await token(["grant_type": "refresh_token", "refresh_token": key])
    }

    /// Microsoft offers no such request. There the user removes the app on the account page.
    func revoke(_ key: String) async {
        guard provider == .gmail else { return }
        _ = try? await load(Self.form("https://oauth2.googleapis.com/revoke", ["token": key]))
    }

    private func token(_ values: [String: String]) async throws -> MailTokens {
        let (data, status) = try await load(
            Self.form(provider.tokenAddress, values.merging(["client_id": clientID]) { $1 }))
        if status == 200 { return try Self.decode(data) }
        nonisolated struct Problem: Decodable { let error: String }
        let problem = try? JSONDecoder().decode(Problem.self, from: data).error
        throw ["invalid_grant", "interaction_required"].contains(problem)
            ? MailError.signedOut : MailError.refused(status)
    }

    private static func form(_ address: String, _ values: [String: String]) -> URLRequest {
        var request = URLRequest(url: URL(string: address)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(values.formEncoded.utf8)
        return request
    }

    // MARK: Reading

    func address(_ token: MailTokens) async throws -> String {
        switch provider {
        case .gmail:
            nonisolated struct Profile: Decodable { let emailAddress: String }
            return try await get(Self.gmail + "profile?fields=emailAddress", token, as: Profile.self).emailAddress
        case .outlook:
            // The identity comes straight from Microsoft over HTTPS, so it needs no other proof.
            nonisolated struct Identity: Decodable {
                let address: String
                enum CodingKeys: String, CodingKey { case address = "preferred_username" }
            }
            let parts = token.identity?.split(separator: ".") ?? []
            guard parts.count == 3, let data = Data(base64URL: parts[1]) else { throw MailError.unreadable }
            return try Self.decode(data, as: Identity.self).address
        }
    }

    /// The number of unread messages, and the newest ten. Messages in `known` are not asked for again.
    func inbox(_ token: MailTokens, of account: MailAccount, known: [MailDroplet.Message]) async throws -> (
        unread: Int, messages: [MailDroplet.Message]
    ) {
        switch provider {
        case .gmail: try await gmail(token, account, known)
        case .outlook: try await outlook(token, account)
        }
    }

    private static let gmail = "https://gmail.googleapis.com/gmail/v1/users/me/"
    private static let graph = "https://graph.microsoft.com/v1.0/me/mailFolders/inbox"

    private func gmail(
        _ token: MailTokens, _ account: MailAccount, _ known: [MailDroplet.Message]
    ) async throws -> (unread: Int, messages: [MailDroplet.Message]) {
        nonisolated struct Label: Decodable { let messagesUnread: Int? }
        nonisolated struct List: Decodable {
            nonisolated struct Item: Decodable { let id: String }
            let messages: [Item]?
        }
        nonisolated struct Message: Decodable {
            nonisolated struct Header: Decodable { let name: String, value: String }
            nonisolated struct Payload: Decodable { let headers: [Header]? }
            let id: String
            let internalDate: String
            let payload: Payload?
        }
        let unread = try await get(Self.gmail + "labels/INBOX?fields=messagesUnread", token, as: Label.self)
        let list = try await get(
            Self.gmail + "messages?labelIds=INBOX&labelIds=UNREAD&maxResults=10&fields=messages/id", token,
            as: List.self)
        var messages: [MailDroplet.Message] = []
        for item in list.messages ?? [] {
            let page = URL(string: "\(account.page)#inbox/\(item.id.formEncoded)")
            if let old = known.first(where: { $0.page == page }) {
                messages.append(old)
                continue
            }
            let found = try await get(
                Self.gmail + "messages/\(item.id.formEncoded)?format=metadata&metadataHeaders=From"
                    + "&metadataHeaders=Subject&metadataHeaders=Message-ID&fields=id,internalDate,payload/headers",
                token, as: Message.self)
            func header(_ name: String) -> String? {
                found.payload?.headers?.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
            }
            messages.append(
                MailDroplet.Message(
                    id: Self.trimmed(header("Message-ID")) ?? found.id, subject: header("Subject") ?? "",
                    sender: header("From") ?? "",
                    date: Date(timeIntervalSince1970: (Double(found.internalDate) ?? 0) / 1000),
                    account: account.address, page: page))
        }
        return (unread.messagesUnread ?? messages.count, messages)
    }

    private func outlook(
        _ token: MailTokens, _ account: MailAccount
    ) async throws -> (unread: Int, messages: [MailDroplet.Message]) {
        nonisolated struct Folder: Decodable { let unreadItemCount: Int }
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
            }
            let value: [Item]
        }
        let folder = try await get(Self.graph + "?$select=unreadItemCount", token, as: Folder.self)
        // Sorting by date needs the date in the filter too.
        let filter = "receivedDateTime ge 1970-01-02T00:00:00Z and isRead eq false".formEncoded
        let list = try await get(
            Self.graph + "/messages?$select=id,subject,from,receivedDateTime,internetMessageId,webLink&$top=10"
                + "&$orderby=receivedDateTime%20desc&$filter=" + filter, token, as: List.self)
        let messages = list.value.map { item in
            MailDroplet.Message(
                id: Self.trimmed(item.internetMessageId) ?? item.id, subject: item.subject ?? "",
                sender: item.from?.emailAddress?.name ?? item.from?.emailAddress?.address ?? "",
                date: item.receivedDateTime, account: account.address,
                page: item.webLink.flatMap(URL.init).flatMap { $0.scheme == "https" ? $0 : nil } ?? account.page)
        }
        return (folder.unreadItemCount, messages)
    }

    private static func trimmed(_ id: String?) -> String? {
        id.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    private func get<Value: Decodable>(
        _ address: String, _ token: MailTokens, as type: Value.Type
    ) async throws -> Value {
        guard let url = URL(string: address) else { throw MailError.unreadable }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token.access)", forHTTPHeaderField: "Authorization")
        let (data, status) = try await load(request)
        switch status {
        case 200: return try Self.decode(data)
        default: throw MailError.refused(status)
        }
    }

    private static func decode<Value: Decodable>(_ data: Data, as type: Value.Type = Value.self) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let value = try? decoder.decode(type, from: data) else { throw MailError.unreadable }
        return value
    }
}

// MARK: The browser window

/// Shows the provider's page in the system's sign-in window. Only macOS and the provider see what is typed there.
final class MailSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func run(_ client: MailClient) async throws -> MailTokens {
        let (state, verifier) = (Self.random(), Self.random())
        guard let page = client.signInPage(state: state, challenge: Self.challenge(verifier)) else {
            throw MailError.unreadable
        }
        let (answers, answer) = AsyncStream.makeStream(of: Result<URL, MailError>.self)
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
            return try await client.exchange(MailClient.code(in: result.get(), state: state), verifier: verifier)
        }
        throw MailError.unreadable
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
