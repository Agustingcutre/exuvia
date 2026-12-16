import ManagedSettings
import ManagedSettingsUI
import UIKit

/// The screen shown when the user opens an app paused by OFFLINE.
/// Calm, on-brand and non-judgemental. The user can always end the session
/// from EXUVIA; the shield itself offers only "close".
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    private var isSpanish: Bool { Locale.preferredLanguages.first?.hasPrefix("es") == true }

    private func configuration() -> ShieldConfiguration {
        let obsidian = UIColor(red: 0x10 / 255, green: 0x12 / 255, blue: 0x10 / 255, alpha: 1)
        let bone = UIColor(red: 0xEE / 255, green: 0xED / 255, blue: 0xE5 / 255, alpha: 1)
        let ash = UIColor(red: 0xA0 / 255, green: 0xA3 / 255, blue: 0x9C / 255, alpha: 1)
        let growth = UIColor(red: 0xC5 / 255, green: 0xE9 / 255, blue: 0x9B / 255, alpha: 1)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: obsidian,
            icon: UIImage(named: "ShieldMark"),
            title: .init(text: isSpanish ? "Estás OFFLINE" : "You’re OFFLINE", color: bone),
            subtitle: .init(text: isSpanish ? "Esta app vuelve cuando termine tu sesión. Ahora, vive." : "This app returns when your session ends. For now, go live.", color: ash),
            primaryButtonLabel: .init(text: isSpanish ? "Cerrar" : "Close", color: obsidian),
            primaryButtonBackgroundColor: growth,
            secondaryButtonLabel: nil
        )
    }

    override func configuration(shielding application: Application) -> ShieldConfiguration { configuration() }
    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { configuration() }
    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { configuration() }
    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { configuration() }
}
