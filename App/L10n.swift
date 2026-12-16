import Foundation

/// Thin wrapper over Localizable.strings (en + ar).
/// The system language picks the table; SwiftUI layout direction
/// follows automatically (RTL for Arabic, LTR for English).
enum L10n {
    static func text(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
    }
}
