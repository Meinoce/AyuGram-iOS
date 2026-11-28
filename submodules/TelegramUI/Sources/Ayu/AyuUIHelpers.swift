import Foundation
import UIKit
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
