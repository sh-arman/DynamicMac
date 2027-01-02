import AppKit
import DesignSystem
import SwiftUI

/// Shown on the About page.
private enum Creator {
    static let name = "Shajedul Hasan Arman"
    static let description = """
        I'm Shajedul Hasan Arman, a Computer Science PhD student at the University of Central Florida (UCF) and an AI \
        and machine learning researcher. My research applies machine learning to healthcare, including knee \
        osteoarthritis and dental health.

        I also have professional experience as a software engineer, and I created DynamicMac as an open-source project.
        """
    static let emails = ["armanhassan504@gmail.com", "arman98.uap@gmail.com"]
    static let links: [(title: String, symbol: String, address: String)] = [
        ("LinkedIn", "person.crop.square", "https://www.linkedin.com/in/armanhasan98/"),
        ("Website", "globe", "https://sh-arman.github.io/"),
        ("Google Scholar", "graduationcap", "https://scholar.google.com/citations?user=HgD7uIAAAAAJ&hl=en"),
        ("GitHub", "chevron.left.forwardslash.chevron.right", "https://github.com/sh-arman"),
    ]
}

struct AboutPage: View {
    var body: some View {
        Section {
            VStack(spacing: Spacing.small) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112)
                    .accessibilityHidden(true)
                Text("DynamicMac").font(.pageTitle)
                Text("Version \(value("CFBundleShortVersionString")) (build \(value("CFBundleVersion")))")
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.small)
        }
        Section("Creator") {
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(Creator.name).font(.headline)
                Text(Creator.description).foregroundStyle(.secondary)
            }
            ForEach(Creator.links, id: \.address) { link in
                if let url = URL(string: link.address) {
                    Link(destination: url) { Label(link.title, systemImage: link.symbol) }
                }
            }
            ForEach(Creator.emails, id: \.self) { email in
                if let url = URL(string: "mailto:\(email)") {
                    Link(destination: url) { Label(email, systemImage: "envelope") }
                }
            }
        }
        Section {
            DocumentButton(.privacy)
            DocumentButton(.licenses)
        } header: {
            Text("Legal")
        } footer: {
            Text(
                "DynamicMac is free, open source software under the MIT license. Anyone may use, study, change and share it."
            )
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.small)
        }
    }

    private func value(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "–"
    }
}

/// A text that comes with the app.
enum Document: String, CaseIterable {
    case privacy = "Privacy Policy"
    case licenses = "Licenses and Acknowledgements"

    /// Paragraphs of the Markdown file. Those that start with "# " are headings.
    var paragraphs: [String] {
        let name = self == .privacy ? "PrivacyPolicy" : "Licenses"
        guard let url = Bundle.module.url(forResource: name, withExtension: "md"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .newlines) }
    }
}

struct DocumentButton: View {
    private let document: Document
    @State private var isOpen = false

    init(_ document: Document) { self.document = document }

    var body: some View {
        Button("\(document.rawValue)…") { isOpen = true }
            .sheet(isPresented: $isOpen) {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Spacing.medium) {
                            ForEach(Array(document.paragraphs.enumerated()), id: \.offset) { paragraph($0.element) }
                        }
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Spacing.large)
                    }
                    Divider()
                    Button("Done") { isOpen = false }
                        .keyboardShortcut(.defaultAction)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(Spacing.medium)
                }
                .frame(width: 560, height: 520)
            }
    }

    @ViewBuilder private func paragraph(_ text: String) -> some View {
        if text.hasPrefix("#") {
            Text(text.drop { $0 == "#" || $0 == " " })
                .font(text.hasPrefix("##") ? .headline : .title2.bold())
                .accessibilityAddTraits(.isHeader)
        } else {
            Text(LocalizedStringKey(text)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
