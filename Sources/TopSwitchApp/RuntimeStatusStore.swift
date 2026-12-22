import Combine
import Foundation

/// 运行期核心状态单一数据源（消除 AppDelegate 与 AppState 之间的影子状态同步）
@MainActor
final class RuntimeStatusStore: ObservableObject {
    @Published var isAccessibilityTrusted: Bool = false
    @Published var isEventTapRunning: Bool = false
    @Published var hotKeyRegistrationError: String?
}
