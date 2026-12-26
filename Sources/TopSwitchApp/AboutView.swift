import SwiftUI
import TopSwitchCore

enum AboutLink: CaseIterable {
    case developer
    case project
    case question
    case feature
    case bug

    static let owner = "Gotit-zhx"

    private static let profile: URL = makeGitHubURL(path: "/\(owner)")
    private static let repository: URL = makeGitHubURL(path: "/\(owner)/top-switch")

    var url: URL {
        switch self {
        case .developer: return Self.profile
        case .project: return Self.repository
        case .question: return Self.issue("question.yml")
        case .feature: return Self.issue("feature_request.yml")
        case .bug: return Self.issue("bug_report.yml")
        }
    }

    private static func makeGitHubURL(path: String, queryItems: [URLQueryItem]? = nil) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "github.com"
        components.path = path
        components.queryItems = queryItems
        guard let url = components.url else {
            preconditionFailure("Invalid static GitHub URL for path: \(path)")
        }
        return url
    }

    private static func issue(_ template: String) -> URL {
        makeGitHubURL(
            path: "/\(owner)/top-switch/issues/new",
            queryItems: [URLQueryItem(name: "template", value: template)]
        )
    }
}

/// Links open in the user's browser. Nothing is sent when this pane appears.
struct AboutView: View {
    let version: String?

    var body: some View {
        Section {
            HStack(spacing: DesignTokens.Spacing.xl) {
                AppBrandIconView(size: 72)
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.md) {
                        Text(L10n.string("app.name")).font(.title3.weight(.semibold))
                        if let version {
                            Text(version).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Text(L10n.string("about.summary"))
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        Text(L10n.string("about.developer")).foregroundStyle(.secondary)
                        Link("@\(AboutLink.owner)", destination: AboutLink.developer.url)
                            .accessibilityIdentifier("about.link.developer")
                    }
                    .font(.callout)
                }
                Spacer()
                Link(destination: AboutLink.project.url) {
                    Label(L10n.string("about.project"), systemImage: "arrow.up.right.square")
                }
                .fixedSize()
                .accessibilityIdentifier("about.link.project")
            }
            .padding(.vertical, DesignTokens.Spacing.xs)
        }
        Section {
            HStack(spacing: DesignTokens.Spacing.xl) {
                Text(L10n.string("about.public"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DesignTokens.Spacing.md)
                Menu(L10n.string("about.feedback")) { feedbackLinks }
                    .fixedSize()
                    .accessibilityHint(L10n.string("about.public"))
                    .accessibilityIdentifier("about.menu.feedback")
            }
            .padding(.vertical, DesignTokens.Row.verticalPadding)
        }
    }

    @ViewBuilder
    var feedbackLinks: some View {
        Link(L10n.string("about.question"), destination: AboutLink.question.url)
            .accessibilityIdentifier("about.link.question")
        Link(L10n.string("about.feature"), destination: AboutLink.feature.url)
            .accessibilityIdentifier("about.link.feature")
        Link(L10n.string("about.bug"), destination: AboutLink.bug.url)
            .accessibilityIdentifier("about.link.bug")
    }
}
