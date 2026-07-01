import Foundation

struct ApplicationBundleInspector {
    func application(at url: URL) -> CurrentApplicationContext? {
        guard let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier,
              !bundleID.isEmpty
        else {
            return nil
        }

        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent

        return CurrentApplicationContext(name: name, bundleID: bundleID)
    }
}
