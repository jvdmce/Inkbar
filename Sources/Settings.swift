import Foundation
import ServiceManagement

enum CornerSize: Int, CaseIterable {
    case off = 0, small, medium, large

    var radius: CGFloat {
        switch self {
        case .off: 0
        case .small: 10
        case .medium: 16
        case .large: 24
        }
    }

    var label: String {
        switch self {
        case .off: "Off"
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }
}

enum DisplayScope: Int, CaseIterable {
    case all = 0, builtIn, external

    var label: String {
        switch self {
        case .all: "All"
        case .builtIn: "Built-in"
        case .external: "External"
        }
    }

    func includes(isBuiltIn: Bool) -> Bool {
        switch self {
        case .all: true
        case .builtIn: isBuiltIn
        case .external: !isBuiltIn
        }
    }
}

@MainActor
final class Settings {
    private enum Key: String, CaseIterable {
        case blackMenuBar, cornerSize, roundBottom, displayScope, iconHidden
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Key.blackMenuBar.rawValue: true])
    }

    var enabled: Bool {
        get { defaults.bool(forKey: Key.blackMenuBar.rawValue) }
        set { defaults.set(newValue, forKey: Key.blackMenuBar.rawValue) }
    }

    var cornerSize: CornerSize {
        get { CornerSize(rawValue: defaults.integer(forKey: Key.cornerSize.rawValue)) ?? .off }
        set { defaults.set(newValue.rawValue, forKey: Key.cornerSize.rawValue) }
    }

    var roundBottom: Bool {
        get { defaults.bool(forKey: Key.roundBottom.rawValue) }
        set { defaults.set(newValue, forKey: Key.roundBottom.rawValue) }
    }

    var displayScope: DisplayScope {
        get { DisplayScope(rawValue: defaults.integer(forKey: Key.displayScope.rawValue)) ?? .all }
        set { defaults.set(newValue.rawValue, forKey: Key.displayScope.rawValue) }
    }

    var iconHidden: Bool {
        get { defaults.bool(forKey: Key.iconHidden.rawValue) }
        set {
            if newValue {
                defaults.set(true, forKey: Key.iconHidden.rawValue)
            } else {
                defaults.removeObject(forKey: Key.iconHidden.rawValue)
            }
        }
    }

    func resetAppearance() {
        for key in Key.allCases { defaults.removeObject(forKey: key.rawValue) }
    }
}

/// Login registration is owned by macOS. Reading it never registers the app.
@MainActor
protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

@MainActor
struct LoginItem {
    let service: any LoginService

    init(service: any LoginService = SMAppService.mainApp) { self.service = service }

    enum State: Equatable {
        case off, on, needsApproval, unavailable
    }

    var state: State {
        switch service.status {
        case .enabled: .on
        case .notRegistered: .off
        case .requiresApproval: .needsApproval
        case .notFound: .unavailable
        @unknown default: .unavailable
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        switch (state, enabled) {
        case (.off, true), (.unavailable, true): try service.register()
        case (.on, false), (.needsApproval, false): try service.unregister()
        default: break
        }
    }
}
