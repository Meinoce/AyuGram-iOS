import Foundation
import UIKit
import UserNotifications
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AlertUI
import PresentationDataUtils
import UndoUI

public enum AyuSendConfirmationKind {
    case sticker
    case gif
    case voice
    case round
}

public func ayuConfirmSendIfNeeded(
    context: AccountContext,
    present: (ViewController) -> Void,
    kind: AyuSendConfirmationKind,
    proceed: @escaping () -> Void
) {
    let settings = AyuSettings.shared.data
    let needsConfirm: Bool
    let titleKey: String
    switch kind {
    case .sticker:
        needsConfirm = settings.stickerConfirmation
        titleKey = "StickerConfirmation"
    case .gif:
        needsConfirm = settings.gifConfirmation
        titleKey = "GIFConfirmation"
    case .voice:
        needsConfirm = settings.voiceConfirmation
        titleKey = "VoiceConfirmation"
    case .round:
        needsConfirm = settings.roundConfirmation
        titleKey = "RoundConfirmation"
    }

    guard needsConfirm else {
        proceed()
        return
    }

    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
    let alert = textAlertController(
        context: context,
        title: AyuStrings.get(titleKey, languageCode: lang),
        text: AyuStrings.get("ConfirmSend", languageCode: lang) + "?",
        actions: [
            TextAlertAction(type: .genericAction, title: AyuStrings.get("Cancel", languageCode: lang), action: {}),
            TextAlertAction(type: .defaultAction, title: AyuStrings.get("ConfirmSend", languageCode: lang), action: {
                proceed()
            })
        ]
    )
    present(alert)
}

public final class AyuStreamerModeManager: @unchecked Sendable {
    public static let shared = AyuStreamerModeManager()

    private var observer: NSObjectProtocol?
    private weak var blurView: UIVisualEffectView?
    private var getTopWindow: (() -> UIWindow?)?
    private var isStarted = false

    private init() {}

    public func startObserving(getTopWindow: @escaping () -> UIWindow?) {
        self.getTopWindow = getTopWindow
        guard !self.isStarted else { return }
        self.isStarted = true

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.observer = NotificationCenter.default.addObserver(
                forName: UIScreen.capturedDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.updateOverlay()
            }
            self.updateOverlay()
        }
    }

    public func updateOverlay() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let enabled = AyuSettings.shared.data.streamerMode
            let window = self.getTopWindow?()
            let captured = window?.screen.isCaptured ?? false
            if enabled && captured {
                self.showBlurIfNeeded(in: window)
            } else {
                self.hideBlur()
            }
        }
    }

    private func showBlurIfNeeded(in window: UIWindow?) {
        guard self.blurView == nil, let window else { return }

        let effect = UIBlurEffect(style: .systemMaterialDark)
        let view = UIVisualEffectView(effect: effect)
        view.frame = window.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.tag = 0x415955 // 'AYU'

        let label = UILabel()
        label.text = "AyuGram Streamer Mode"
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 18.0, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.contentView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.contentView.centerYAnchor)
        ])

        window.addSubview(view)
        self.blurView = view
    }

    private func hideBlur() {
        self.blurView?.removeFromSuperview()
        self.blurView = nil
    }
}

public func ayuInitialTriggerSignal(_ signal: Signal<Void, NoError>) -> Signal<Void?, NoError> {
    return Signal<Void?, NoError>.single(nil) |> then(signal |> map { Optional<Void>.some(()) })
}

public func ayuConfirmStoryOpenIfNeeded(
    context: AccountContext,
    present: (ViewController) -> Void,
    proceed: @escaping () -> Void
) {
    let ghost = AyuSettings.shared.ghostSettings(for: context.account.peerId)
    guard ghost.suggestGhostModeBeforeViewingStory,
          ghost.sendReadStories,
          !ghost.isGhostModeActive else {
        proceed()
        return
    }
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
    let alert = textAlertController(
        context: context,
        title: AyuStrings.get("GhostStoryAlertTitle", languageCode: lang),
        text: AyuStrings.get("GhostStoryAlertText", languageCode: lang),
        actions: [
            TextAlertAction(type: .genericAction, title: AyuStrings.get("OpenAnyway", languageCode: lang), action: {
                proceed()
            }),
            TextAlertAction(type: .defaultAction, title: AyuStrings.get("EnableGhostAndOpen", languageCode: lang), action: {
                AyuSettings.shared.setGhostModeEnabled(true, accountPeerId: context.account.peerId)
                proceed()
            })
        ]
    )
    present(alert)
}

public func ayuPresentToast(on controller: ViewController?, text: String, context: AccountContext) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let undo = UndoOverlayController(
        presentationData: presentationData,
        content: .info(title: nil, text: text, timeout: nil, customUndoText: nil),
        elevatedLayout: false,
        action: { _ in return false }
    )
    controller?.present(undo, in: .current)
}

// Only IDs are used for routing. Never copy sender names or message text to the lock screen.
enum AyuAlerts {
    static let registrationError = Atomic<Int?>(value: nil)
    static func send(context: AccountContext, id: EngineMessage.Id, thread: Int64?, kind: String, body: String, sound: Bool) {
        let content = UNMutableNotificationContent()
        content.title = "AyuGram"
        content.body = body
        if sound { content.sound = .default }
        let account = String(context.account.id.int64)
        let peer = String(id.peerId.toInt64())
        content.threadIdentifier = "ayu.\(account).\(peer)"
        content.userInfo = ["accountId": account, "peerId": peer, "messageId.namespace": id.namespace, "messageId.id": id.id]
        if let thread { content.userInfo["threadId"] = thread }
        let archive = kind == "edit" || kind == "delete"
        let key = archive ? content.threadIdentifier + "." + kind : "\(content.threadIdentifier).\(kind).\(id.namespace).\(id.id)"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: key, content: content, trigger: archive ? UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false) : nil), withCompletionHandler: nil)
    }

    static func dialogKey(_ context: AccountContext, _ peer: EnginePeer.Id) -> String {
        return String(context.account.id.int64) + "." + String(peer.toInt64())
    }

    static func watchKey(_ context: AccountContext, _ id: EngineMessage.Id) -> String {
        return "\(context.account.id.int64).\(id.peerId.toInt64()).\(id.id)"
    }

    static func check(ru: Bool, present: @escaping (String) -> Void) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            DispatchQueue.main.async {
                let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                let registered = UIApplication.shared.isRegisteredForRemoteNotifications
                let bundle = Bundle.main.bundleIdentifier ?? "?"
                var profile = ru ? "не удалось прочитать" : "unknown"
                if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
                   let data = try? Data(contentsOf: url),
                   let start = data.range(of: Data("<?xml".utf8)),
                   let end = data.range(of: Data("</plist>".utf8)), start.lowerBound < end.upperBound,
                   let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], options: [], format: nil) as? [String: Any],
                   let entitlements = plist["Entitlements"] as? [String: Any],
                   let appId = entitlements["application-identifier"] as? String {
                    if !appId.hasSuffix("." + bundle) {
                        profile = ru ? "App ID не совпадает с Bundle ID" : "App ID mismatch"
                    } else {
                        profile = entitlements["aps-environment"] as? String ?? (ru ? "нет aps-environment" : "missing aps-environment")
                    }
                }
                let permission = allowed ? (ru ? "разрешены" : "allowed") : (ru ? "нет разрешения" : "not authorized")
                let token = registered ? (ru ? "регистрация есть" : "registered") : (ru ? "нет регистрации" : "not registered")
                let errorCode = registrationError.with { $0 }
                let status = errorCode.map { (ru ? "Ошибка " : "Error ") + String($0) } ?? token
                let alerts = settings.alertSetting == .enabled ? "✓" : "—"
                let sound = settings.soundSetting == .enabled ? "✓" : "—"
                let options = ru ? "Баннеры \(alerts) · Звук \(sound)" : "Alerts \(alerts) · Sound \(sound)"
                let report = "\(bundle)\niOS: \(permission)\n\(options)\nAPNs: \(status)\n\(ru ? "Профиль" : "Profile"): \(profile)"
                guard allowed else {
                    present(report + (ru ? "\nПроверьте Настройки iOS → Уведомления → AyuGram." : "\nCheck iOS Settings → Notifications → AyuGram."))
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "AyuGram"
                content.body = ru ? "Локальное уведомление работает. Доставка с сервера не проверена." : "Local alerts work. Server delivery is untested."
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
                center.add(UNNotificationRequest(identifier: "ayu.test", content: content, trigger: trigger)) { error in
                    DispatchQueue.main.async {
                        let result = error == nil ? (ru ? "Локальный тест через 3 секунды." : "Local test in 3 seconds.") : (ru ? "Ошибка локального теста." : "Local test failed.")
                        present(report + "\n" + result)
                    }
                }
            }
        }
    }
}
