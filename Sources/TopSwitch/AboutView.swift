import SwiftUI
import TopSwitchCore

enum AboutLink: CaseIterable {
    case developer, project, question, feature, bug

    static let owner = "Gotit-zhx"
    private static let profile = URL(string: "https://github.com/\(owner)")!
    private static let repository = profile.appendingPathComponent("top-switch")

    var url: URL {
        switch self {
        case .developer: return Self.profile
        case .project: return Self.repository
        case .question: return Self.issue("question.md")
        case .feature: return Self.issue("feature_request.md")
        case .bug: return Self.issue("bug_report.md")
        }
    }

    private static func issue(_ template: String) -> URL {
        repository.appendingPathComponent("issues/new")
            .appending(queryItems: [URLQueryItem(name: "template", value: template)])
    }
}

/// Links open in the user's browser. Nothing is sent when this pane appears.
struct AboutView: View {
    let version: String?

    var body: some View {
        Section {
            HStack(spacing: 14) {
                AppBrandIconView(size: 72)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(L10n.string("app.name")).font(.title2.bold())
                        if let version {
                            Text(version).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Text(L10n.string("about.summary"))
                    HStack(spacing: 5) {
                        Text(L10n.string("about.developer")).foregroundStyle(.secondary)
                        Link("@\(AboutLink.owner)", destination: AboutLink.developer.url)
                    }
                    .font(.callout)
                }
                Spacer()
                Link(destination: AboutLink.project.url) {
                    Label(L10n.string("about.project"), systemImage: "arrow.up.right.square")
                }
                .fixedSize()
            }
            .padding(.vertical, 4)
        }
        Section {
            feedback(.question, "about.question", symbol: "questionmark.bubble")
            feedback(.feature, "about.feature", symbol: "lightbulb")
            feedback(.bug, "about.bug", symbol: "ladybug")
        } header: {
            Text(L10n.string("about.feedback"))
        } footer: {
            Text(L10n.string("about.public"))
        }
    }

    private func feedback(_ link: AboutLink, _ key: String, symbol: String) -> some View {
        Link(destination: link.url) {
            HStack(spacing: 10) {
                SettingsRowIcon(symbol: symbol)
                Text(L10n.string(key)).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.string("about.public"))
    }
}
