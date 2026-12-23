import DesignSystem
import SwiftUI

/// Gmail or Outlook, with its true state and the one button that helps.
struct OnlineCard: View {
    let online: OnlineAccounts
    let provider: OnlineProvider
    /// "Mail" or "Calendar".
    let part: String
    let isUsed: (OnlineAccount) -> Bool
    let status: (OnlineAccount) -> (checkedAt: Date?, problem: OnlineError?)
    let showOptions: () -> Void

    var body: some View {
        let accounts = online.connected.filter { $0.provider == provider }
        let problem = accounts.compactMap { status($0).problem }.first
        let isAvailable = OnlineProvider.available.contains(provider)
        let used = accounts.filter(isUsed)
        ConnectionCard(
            name: name, state: state(accounts, used, problem, isAvailable),
            detail: detail(accounts, problem, isAvailable)
        ) {
            if [.signedOut, .notAllowed].contains(problem) {
                Button("Sign In Again") { Task { await online.signIn(to: provider) } }.disabled(online.isSigningIn)
            } else if accounts.isEmpty, isAvailable {
                Button(online.isSigningIn ? "Waiting…" : "Connect") { Task { await online.signIn(to: provider) } }
                    .disabled(online.isSigningIn)
            }
            if !accounts.isEmpty { Button("Manage", action: showOptions) }
        }
    }

    private var name: String {
        part == "Calendar" ? "\(provider == .gmail ? "Google" : "Outlook") Calendar" : provider.name
    }

    private func state(
        _ accounts: [OnlineAccount], _ used: [OnlineAccount], _ problem: OnlineError?, _ isAvailable: Bool
    ) -> ConnectionState {
        if problem != nil { return .problem("Needs attention") }
        if !accounts.isEmpty {
            if used.isEmpty { return .off("\(part) is off") }
            let isChecked = used.allSatisfy { status($0).checkedAt != nil }
            return isChecked ? .connected : .off("Checking…")
        }
        return .off(isAvailable ? "Not connected" : "Not ready in this version")
    }

    private func detail(_ accounts: [OnlineAccount], _ problem: OnlineError?, _ isAvailable: Bool) -> String {
        if let problem { return problem.text(provider.name) }
        if let first = accounts.first {
            return accounts.count == 1 ? first.address : "\(first.address) and \(accounts.count - 1) more"
        }
        return isAvailable
            ? "Mail and calendar. You sign in on \(provider.company)'s own page."
            : "DynamicMac is not registered with \(provider.company) yet, so nobody can sign in."
    }
}

enum ConnectionState: Equatable {
    case connected
    case off(String)
    case problem(String)

    var title: String {
        switch self {
        case .connected: "Connected"
        case .off(let title), .problem(let title): title
        }
    }

    var symbol: String {
        switch self {
        case .connected: "checkmark.circle.fill"
        case .off: "circle.dashed"
        case .problem: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .connected: .green
        case .off: .secondary
        case .problem: .orange
        }
    }
}

/// One service: its name, whether it works, and what to do next.
struct ConnectionCard<Actions: View>: View {
    let name: String
    let state: ConnectionState
    let detail: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            Text(name).font(.cardTitle)
            Label(state.title, systemImage: state.symbol).font(.detail).foregroundStyle(state.color)
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: Spacing.snug) { actions }.quietButton().controlSize(.small)
        }
        .padding(Spacing.card)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface(radius: Radius.widget)
    }
}
