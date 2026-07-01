import Foundation

enum AppBehaviorRule: String, Codable, CaseIterable, Hashable {
    case enabled
    case disabled
    case auto
}
