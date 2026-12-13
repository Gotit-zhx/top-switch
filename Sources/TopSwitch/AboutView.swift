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
                        Text(L10n.string("app.name")).font(.title3.weight(.semibold))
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
            HStack(spacing: 14) {
                Text(L10n.string("about.public"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Menu(L10n.string("about.feedback")) { feedbackLinks }
                    .fixedSize()
                    .accessibilityHint(L10n.string("about.public"))
            }
            .padding(.vertical, 3)
        }
    }

    var feedbackLinks: some View {
        Group {
            Link(L10n.string("about.question"), destination: AboutLink.question.url)
            Link(L10n.string("about.feature"), destination: AboutLink.feature.url)
            Link(L10n.string("about.bug"), destination: AboutLink.bug.url)
        }
    }
}
