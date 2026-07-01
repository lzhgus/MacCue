import Foundation

struct MenuCommandPerformer {
    func perform(
        path: [String],
        in menuItems: [ScannedMenuItem],
        prepareTargetApplication: () -> Void,
        scheduleExecution: (@escaping () -> Void) -> Void,
        execute: @escaping (ScannedMenuItem) -> Bool
    ) -> Bool {
        guard let item = findMenuItem(path: path, in: menuItems) else {
            return false
        }

        prepareTargetApplication()
        scheduleExecution {
            _ = execute(item)
        }
        return true
    }

    private func findMenuItem(path: [String], in items: [ScannedMenuItem]) -> ScannedMenuItem? {
        for item in items {
            if item.menuPath == path {
                return item
            }
            if let child = findMenuItem(path: path, in: item.children) {
                return child
            }
        }

        return nil
    }
}
