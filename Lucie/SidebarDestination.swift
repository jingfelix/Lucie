import SwiftUI

enum SidebarDestination: String, CaseIterable, Identifiable {
    case records
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .records:
            return "记录"
        case .settings:
            return "设置"
        }
    }

    var icon: String {
        switch self {
        case .records:
            return "list.bullet.rectangle.portrait"
        case .settings:
            return "gearshape"
        }
    }
}
