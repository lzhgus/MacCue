import Foundation

struct AppBehaviorSetting: Identifiable, Codable, Equatable {
    var id: String {
        bundleID
    }

    let bundleID: String
    var behavior: AppBehaviorRule
}
