import CoreKit
import Foundation
import Observation
import Security

nonisolated struct OnlineAccountList: Preferences {
    var accounts: [OnlineAccount] = []
    /// Which build saved the key of each account. See `KeyOwner`.
    var owners: [String: String] = [:]

    enum CodingKeys: String, CodingKey, CaseIterable {
        case accounts = "onlineAccounts"
        case owners = "onlineKeyOwners"
    }
}

/// Whom macOS lets read a key without asking for the password of the Keychain: the team that signed the app, or
/// without a team only the very build that saved it. After an update DynamicMac therefore leaves the key alone until the
/// user has chosen to keep it or to sign in again.
nonisolated enum KeyOwner {
    static let current: String = {
        var code: SecCode?
        var file: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
            SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
            SecCodeCopySigningInformation(file, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
            let info = info as? [CFString: Any]
        else { return "" }
        return info[kSecCodeInfoTeamIdentifier] as? String
            ?? (info[kSecCodeInfoUnique] as? Data)?.map { String(format: "%02x", $0) }.joined() ?? ""
    }()
}

/// The Gmail and Outlook accounts the user signed in to here. One sign-in serves both the mail and the calendar.
@Observable
public final class OnlineAccounts {
    private(set) var isSigningIn = false
    private(set) var problem: String?
    /// Where the user can end an access that the provider did not confirm to have ended.
    private(set) var problemPage: URL?
    /// What a provider confirmed after the last sign-out.
    private(set) var confirmation: String?
    /// Called after a sign-in or a sign-out.
    @ObservationIgnored var changes: [() -> Void] = []
    private let saved: PreferenceStore<OnlineAccountList>
    @ObservationIgnored private var tokens: [String: OnlineTokens] = [:]
    @ObservationIgnored private var renewals: [String: Task<OnlineTokens, any Error>] = [:]
    @ObservationIgnored private let vault: any TokenVault
    @ObservationIgnored private let load: OnlineClient.Load
    @ObservationIgnored private let owner: String

    public convenience init(defaults: UserDefaults) {
        self.init(defaults: defaults, vault: Keychain(), load: OnlineClient.online)
    }

    init(
        defaults: UserDefaults, vault: any TokenVault, owner: String = KeyOwner.current,
        load: @escaping OnlineClient.Load
    ) {
        self.owner = owner
        saved = PreferenceStore(defaults: defaults)
        self.vault = vault
        self.load = load
    }

    var connected: [OnlineAccount] { saved.accounts }

    /// The companies this app talks to over the internet.
    public var services: [String] { Set(connected.map(\.provider.company)).sorted() }

    /// Opens the provider's own page in a browser window. DynamicMac never sees the password.
    func signIn(to provider: OnlineProvider) async {
        guard !isSigningIn else { return }
        isSigningIn = true
        (problem, problemPage, confirmation) = (nil, nil, nil)
        defer { isSigningIn = false }
        do {
            let client = OnlineClient(provider: provider, load: load)
            try await client.checkRegistration()
            // macOS holds this only weakly while the window is open.
            let signIn = OnlineSignIn()
            let new = try await signIn.run(client)
            try await add(new, from: provider)
        } catch {
            problem = (error as? OnlineError ?? .offline).text(provider.name)
        }
    }

    func add(_ new: OnlineTokens, from provider: OnlineProvider) async throws {
        let account = OnlineAccount(provider: provider, address: try new.address)
        guard let key = new.refresh, await save(key, for: account) else { throw OnlineError.notSaved }
        tokens[account.id] = new
        if !connected.contains(account) { saved.accounts.append(account) }
        for change in changes { change() }
    }

    /// Takes over the key that an earlier build saved. macOS asks for the password of this Mac once, so this only
    /// happens after a click.
    func keep(_ account: OnlineAccount) async {
        guard let key = await key(of: account), connected.contains(account) else { return }
        guard await save(key, for: account) else {
            problem = OnlineError.notSaved.text(account.provider.name)
            return
        }
        for change in changes { change() }
    }

    func signOut(of account: OnlineAccount) async {
        saved.accounts.removeAll { $0 == account }
        tokens[account.id] = nil
        for change in changes { change() }
        let key = isReadable(account) ? await key(of: account) : nil
        saved.owners[account.id] = nil
        let isGone = await removeKeys(of: account)
        await end(key, at: account.provider)
        if !isGone { problem = [problem, Self.leftover].compactMap(\.self).joined(separator: " ") }
    }

    /// Ends the access at the provider, and says honestly how that went.
    private func end(_ key: String?, at provider: OnlineProvider) async {
        let isEnded: Bool
        if let key { isEnded = await OnlineClient(provider: provider, load: load).revoke(key) } else { isEnded = false }
        confirmation = isEnded ? "\(provider.company) confirmed that DynamicMac has no access any more." : nil
        problem = isEnded ? nil : provider.stillHasAccess
        problemPage = isEnded ? nil : provider.accessPage
    }

    /// - Returns: What the user still has to do, in sentences. Empty when nothing is left.
    public func signOutOfAll() async -> [String] {
        var open: Set<String> = []
        for account in connected {
            await signOut(of: account)
            if problemPage != nil { open.insert(account.provider.stillHasAccess) }
        }
        return open.sorted() + (await removeKeys() ? [] : [Self.leftover])
    }

    /// Keys of this build whose account is gone, because someone deleted the data of the app but not its keys.
    public func removeOrphans() async {
        for name in await vault.names() where name.hasSuffix(" \(owner)") && !isSigningIn {
            guard !connected.contains(where: { name.hasPrefix("\($0.id) ") }),
                let provider = OnlineProvider.allCases.first(where: { name.hasPrefix("\($0.rawValue):") })
            else { continue }
            let key = await vault.read(name)
            if await vault.remove(name) { await end(key, at: provider) }
        }
    }

    /// Whether an earlier build left a key that belongs to no account here. Looking at the names asks for no password.
    public func hasLeftover() async -> Bool {
        await vault.names().contains { name in
            !connected.contains { name == $0.id || name.hasPrefix("\($0.id) ") }
        }
    }

    /// macOS lets only the build that saved a key delete it.
    public static let leftover =
        "An earlier version left a sign-in in your Keychain. To delete it, search for \"DynamicMac Accounts\" in Keychain Access."

    private func isReadable(_ account: OnlineAccount) -> Bool { saved.owners[account.id] == owner }

    /// Each build has its own entry, because it cannot replace the one of an earlier build. Up to 1.1.1 the name was only
    /// that of the account.
    private func name(of account: OnlineAccount, by owner: String) -> String { "\(account.id) \(owner)" }

    private func key(of account: OnlineAccount) async -> String? {
        if let owner = saved.owners[account.id], let key = await vault.read(name(of: account, by: owner)) { return key }
        // The plain name is always from an earlier build, so reading it makes macOS ask.
        return isReadable(account) ? nil : await vault.read(account.id)
    }

    private func save(_ key: String, for account: OnlineAccount) async -> Bool {
        let name = name(of: account, by: owner)
        guard await vault.save(key, as: name) else { return false }
        saved.owners[account.id] = owner
        await removeKeys(of: account, except: name)
        return true
    }

    @discardableResult private func removeKeys(of account: OnlineAccount? = nil, except kept: String? = nil) async
        -> Bool
    {
        var isDone = true
        for name in await vault.names() where name != kept {
            if let account, name != account.id, !name.hasPrefix("\(account.id) ") { continue }
            if await !vault.remove(name) { isDone = false }
        }
        return isDone
    }

    /// Runs a request with a valid pass, and drops the answer if the user signed out meanwhile.
    func ask<Answer: Sendable>(
        _ account: OnlineAccount, _ request: (OnlineClient, OnlineTokens) async throws -> Answer
    ) async throws -> Answer {
        let client = OnlineClient(provider: account.provider, load: load)
        let answer: Answer
        do {
            answer = try await request(client, try await token(for: account, client))
        } catch OnlineError.refused(401) {
            // The provider ended the pass early. One more try, with a new one.
            tokens[account.id] = nil
            answer = try await request(client, try await token(for: account, client))
        }
        guard connected.contains(account) else { throw OnlineError.cancelled }
        return answer
    }

    /// The mail and the calendar may ask at the same time, but a key is only used once.
    private func token(for account: OnlineAccount, _ client: OnlineClient) async throws -> OnlineTokens {
        if let token = tokens[account.id], token.expires > .now { return token }
        if let renewal = renewals[account.id] { return try await renewal.value }
        let renewal = Task { try await renew(account, client) }
        renewals[account.id] = renewal
        defer { renewals[account.id] = nil }
        return try await renewal.value
    }

    private func renew(_ account: OnlineAccount, _ client: OnlineClient) async throws -> OnlineTokens {
        guard isReadable(account) else { throw connected.contains(account) ? OnlineError.updated : .signedOut }
        guard let key = await key(of: account) else { throw OnlineError.signedOut }
        let new = try await client.renew(key)
        // Signing out has deleted the key, so it must not come back.
        guard connected.contains(account) else { throw OnlineError.cancelled }
        // Microsoft gives a new key with each renewal.
        if let next = new.refresh, next != key, await !save(next, for: account) {
            problem = OnlineError.notSaved.text(account.provider.name)
        }
        guard connected.contains(account) else {
            await removeKeys(of: account)
            saved.owners[account.id] = nil
            throw OnlineError.cancelled
        }
        tokens[account.id] = new
        return new
    }
}
