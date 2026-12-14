import Foundation
import Postbox
import SwiftSignalKit

public enum AyuPeerIdDisplay: Int, Codable, CaseIterable {
    case hidden = 0
    case telegramApi = 1
    case botApi = 2
}

public enum AyuChannelBottomButton: Int, Codable, CaseIterable {
    case hidden = 0
    case muteUnmute = 1
    case discussWithFallback = 2
}

public enum AyuTranslationProvider: Int, Codable, CaseIterable {
    case telegram = 0
    case google = 1
    case yandex = 2
    case native = 3
}

public enum AyuSendWithoutSoundOption: Int, Codable, CaseIterable {
    case never = 0
    case inGhostMode = 1
    case always = 2
}

public enum AyuReadExclusion: Int, Codable, CaseIterable {
    case useDefault = 0
    case alwaysRead = 1
    case neverRead = 2
}

public enum AyuTypingExclusion: Int, Codable, CaseIterable {
    case useDefault = 0
    case alwaysType = 1
    case neverType = 2
}

public enum AyuSavingExclusion: Int, Codable, CaseIterable {
    case useDefault = 0
    case alwaysSave = 1
    case neverSave = 2
}

public enum AyuSavingMode: Int, Codable, CaseIterable {
    case allExceptExcluded = 0
    case onlySelected = 1
}

public enum AyuContextMenuVisibility: Int, Codable, CaseIterable {
    case hidden = 0
    case visible = 1
}

public enum AyuDeletedMarkStyle: String, Codable, CaseIterable {
    case trashBin = "🧹"
    case cross = "✕"
    case eyeCrossed = "👁‍🗨"
    case nothing = ""
}

public struct AyuGhostModeAccountSettings: Codable, Equatable {
    public var sendReadMessages: Bool = true
    public var sendReadStories: Bool = true
    public var sendOnlinePackets: Bool = true
    public var sendUploadProgress: Bool = true
    public var sendOfflinePacketAfterOnline: Bool = false

    public var sendReadMessagesLocked: Bool = false
    public var sendReadStoriesLocked: Bool = false
    public var sendOnlinePacketsLocked: Bool = false
    public var sendUploadProgressLocked: Bool = false
    public var sendOfflinePacketAfterOnlineLocked: Bool = false

    public var markReadAfterSend: Bool = true
    public var markReadAfterReaction: Bool = true
    public var markReadAfterPoll: Bool = true
    public var useScheduledMessages: Bool = false
    public var sendWithoutSound: AyuSendWithoutSoundOption = .never
    public var suggestGhostModeBeforeViewingStory: Bool = true

    public init() {}

    public var isGhostModeActive: Bool {
        let readMsgOk = self.sendReadMessagesLocked || !self.sendReadMessages
        let readStoriesOk = self.sendReadStoriesLocked || !self.sendReadStories
        let onlineOk = self.sendOnlinePacketsLocked || !self.sendOnlinePackets
        let uploadOk = self.sendUploadProgressLocked || !self.sendUploadProgress
        let offlineOk = self.sendOfflinePacketAfterOnlineLocked || self.sendOfflinePacketAfterOnline
        return readMsgOk && readStoriesOk && onlineOk && uploadOk && offlineOk
    }

    public var isUseScheduledMessages: Bool {
        return self.isGhostModeActive && self.useScheduledMessages
    }

    public var shouldSendWithoutSound: Bool {
        switch self.sendWithoutSound {
        case .never:
            return false
        case .inGhostMode:
            return self.isGhostModeActive
        case .always:
            return true
        }
    }

    public mutating func setGhostModeEnabled(_ enabled: Bool) {
        if !self.sendReadMessagesLocked { self.sendReadMessages = !enabled }
        if !self.sendReadStoriesLocked { self.sendReadStories = !enabled }
        if !self.sendOnlinePacketsLocked { self.sendOnlinePackets = !enabled }
        if !self.sendUploadProgressLocked { self.sendUploadProgress = !enabled }
        if !self.sendOfflinePacketAfterOnlineLocked { self.sendOfflinePacketAfterOnline = enabled }
    }
}

public struct AyuSettingsData: Codable, Equatable {
    public static let maxAvatarCorners: Int = 23

    // Ghost Mode
    public var useGlobalGhostMode: Bool = true
    public var globalGhost: AyuGhostModeAccountSettings = AyuGhostModeAccountSettings()
    public var accountGhost: [String: AyuGhostModeAccountSettings] = [:]

    // Per-peer exclusions (keyed by PeerId.toInt64() string)
    public var readExclusions: [String: AyuReadExclusion] = [:]
    public var typingExclusions: [String: AyuTypingExclusion] = [:]
    public var savingExclusions: [String: AyuSavingExclusion] = [:]

    // Spy / Message Saving (Anti-Recall)
    // Optional keys preserve compatibility with previously saved settings.
    public var localAlertFallback: Bool?
    public var screenshotAlerts: Bool?
    public var watchedDialogs: Set<String>?
    public var watchedForwards: [String: Int]?
    public var saveDeletedMessages: Bool = true
    public var saveMessagesHistory: Bool = true
    public var saveForBots: Bool = false
    public var saveAttachments: Bool = true
    public var saveAttachmentsMaxSizeMB: Int = 1024
    public var saveInPrivateChats: Bool = true
    public var saveInPublicChannels: Bool = true
    public var saveInPrivateChannels: Bool = true
    public var saveInPublicGroups: Bool = true
    public var saveInPrivateGroups: Bool = true
    public var savingMode: AyuSavingMode = .allExceptExcluded
    public var saveReadMarks: Bool = true
    public var saveLocalOnline: Bool = true
    public var walMode: Bool = true

    // Filters
    public var filtersEnabled: Bool = true
    public var filtersEnabledInChats: Bool = true
    public var hideFromBlocked: Bool = false
    public var shadowBanIds: [Int64] = []

    // General / QoL
    public var translationProvider: AyuTranslationProvider = .telegram
    public var disableAds: Bool = true
    public var disableStories: Bool = false
    public var disableOpenLinkWarning: Bool = false
    public var collapseSimilarChannels: Bool = false
    public var hideSimilarChannels: Bool = false
    public var disableNotificationsDelay: Bool = false
    public var filterZalgo: Bool = false
    public var improveLinkPreviews: Bool = false
    public var stickerConfirmation: Bool = false
    public var gifConfirmation: Bool = false
    public var voiceConfirmation: Bool = false
    public var roundConfirmation: Bool = false
    public var showMessageSeconds: Bool = false
    public var showPeerId: AyuPeerIdDisplay = .botApi
    public var localPremium: Bool = false
    public var displayGhostStatus: Bool = true
    public var copyUsernameAsLink: Bool = false
    public var ayuForwardEnabled: Bool = true
    public var keepSecretChatMedia: Bool = true

    // Appearance & Branding
    public var appIcon: String = "AyuDefault"
    public var avatarCorners: Int = 23
    public var singleCornerRadius: Bool = false
    public var disableCustomBackgrounds: Bool = false
    public var hidePremiumStatuses: Bool = false
    public var hideNotificationCounters: Bool = false
    public var hideNotificationBadge: Bool = false
    public var hideAllChatsFolder: Bool = false
    public var streamerMode: Bool = false

    // Chats & Message Rendering
    public var showOnlyAddedEmojisAndStickers: Bool = false
    public var unlimitedRecentStickers: Bool = false
    public var showChannelReactions: Bool = true
    public var showGroupReactions: Bool = true
    public var showPrivateChatReactions: Bool = true
    public var channelBottomButton: AyuChannelBottomButton = .discussWithFallback
    public var quickAdminShortcuts: Bool = true
    public var disableGreetingSticker: Bool = false
    public var showMessageShot: Bool = true
    public var replaceBottomInfoWithIcons: Bool = false
    public var deletedMark: String = "🧹"
    public var editedMark: String = "edited"
    public var removeMessageTail: Bool = false
    public var hideFastShare: Bool = false
    public var simpleQuotesAndReplies: Bool = false
    public var semiTransparentDeletedMessages: Bool = true
    public var messageBubbleRadius: Int = 17

    // Context Menu
    public var showHideMessageInContextMenu: AyuContextMenuVisibility = .visible
    public var showUserMessagesInContextMenu: AyuContextMenuVisibility = .visible
    public var showMessageDetailsInContextMenu: AyuContextMenuVisibility = .visible
    public var showRepeatMessageInContextMenu: AyuContextMenuVisibility = .visible
    public var showAddFilterInContextMenu: AyuContextMenuVisibility = .visible

    // Message Shot preferences
    public var shotShowBackground: Bool = true
    public var shotShowDate: Bool = false
    public var shotShowReactions: Bool = false
    public var shotShowColorfulReplies: Bool = true
    public var shotRevealSpoilers: Bool = true

    public init() {}
}

public final class AyuSettings: @unchecked Sendable {
    public static let shared = AyuSettings()

    private static let storageKey = "com.radolyn.ayugram.ios.settings.v1"
    private let lock = NSLock()
    private var _data: AyuSettingsData
    private let defaults: UserDefaults
    private let promise: ValuePromise<AyuSettingsData>

    private init() {
        let group = "group.\(Bundle.main.bundleIdentifier ?? "ph.telegra.Telegraph")"
        let suite: UserDefaults
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil {
            suite = UserDefaults(suiteName: group) ?? .standard
        } else {
            suite = .standard
        }
        self.defaults = suite
        if let rawData = suite.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(AyuSettingsData.self, from: rawData) {
            self._data = decoded
        } else if let rawData = UserDefaults.standard.data(forKey: Self.storageKey),
                  let decoded = try? JSONDecoder().decode(AyuSettingsData.self, from: rawData) {
            self._data = decoded
        } else {
            self._data = AyuSettingsData()
        }
        self.promise = ValuePromise<AyuSettingsData>(self._data, ignoreRepeated: true)
    }

    public var data: AyuSettingsData {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self._data
    }

    public var signal: Signal<AyuSettingsData, NoError> {
        return self.promise.get()
    }

    public func update(_ transform: (inout AyuSettingsData) -> Void) {
        self.lock.lock()
        var copy = self._data
        transform(&copy)
        copy.avatarCorners = max(0, min(AyuSettingsData.maxAvatarCorners, copy.avatarCorners))
        copy.messageBubbleRadius = max(0, min(17, copy.messageBubbleRadius))
        self._data = copy
        if let encoded = try? JSONEncoder().encode(copy) {
            self.defaults.set(encoded, forKey: Self.storageKey)
            if self.defaults !== UserDefaults.standard {
                UserDefaults.standard.set(encoded, forKey: Self.storageKey)
            }
        }
        self.lock.unlock()
        self.promise.set(copy)
        NotificationCenter.default.post(name: NSNotification.Name("AyuSettingsDidChange"), object: nil)
    }

    public func reset() {
        self.update { data in
            data = AyuSettingsData()
        }
    }

    // MARK: - Ghost Mode Helpers

    public func ghostSettings(for accountPeerId: PeerId?) -> AyuGhostModeAccountSettings {
        self.lock.lock()
        defer { self.lock.unlock() }
        if self._data.useGlobalGhostMode || accountPeerId == nil {
            return self._data.globalGhost
        }
        let key = "\(accountPeerId!.toInt64())"
        return self._data.accountGhost[key] ?? AyuGhostModeAccountSettings()
    }

    public func updateGhostSettings(for accountPeerId: PeerId?, _ transform: (inout AyuGhostModeAccountSettings) -> Void) {
        self.update { data in
            if data.useGlobalGhostMode || accountPeerId == nil {
                transform(&data.globalGhost)
            } else {
                let key = "\(accountPeerId!.toInt64())"
                var existing = data.accountGhost[key] ?? AyuGhostModeAccountSettings()
                transform(&existing)
                data.accountGhost[key] = existing
            }
        }
    }

    public func isGhostModeActive(accountPeerId: PeerId?) -> Bool {
        return self.ghostSettings(for: accountPeerId).isGhostModeActive
    }

    public func setGhostModeEnabled(_ enabled: Bool, accountPeerId: PeerId?) {
        self.updateGhostSettings(for: accountPeerId) { ghost in
            ghost.setGhostModeEnabled(enabled)
        }
    }

    public func effectiveSendReadMessages(accountPeerId: PeerId?, chatPeerId: PeerId?) -> Bool {
        if let chatPeerId {
            let ex = self.readExclusion(for: chatPeerId)
            if ex == .alwaysRead { return true }
            if ex == .neverRead { return false }
        }
        return self.ghostSettings(for: accountPeerId).sendReadMessages
    }

    public func effectiveSendTyping(accountPeerId: PeerId?, chatPeerId: PeerId?) -> Bool {
        if let chatPeerId {
            let ex = self.typingExclusion(for: chatPeerId)
            if ex == .alwaysType { return true }
            if ex == .neverType { return false }
        }
        return self.ghostSettings(for: accountPeerId).sendUploadProgress
    }

    // MARK: - Per-Peer Exclusions

    public func readExclusion(for peerId: PeerId) -> AyuReadExclusion {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self._data.readExclusions["\(peerId.toInt64())"] ?? .useDefault
    }

    public func setReadExclusion(_ value: AyuReadExclusion, for peerId: PeerId) {
        self.update { data in
            let key = "\(peerId.toInt64())"
            if value == .useDefault {
                data.readExclusions.removeValue(forKey: key)
            } else {
                data.readExclusions[key] = value
            }
        }
    }

    public func typingExclusion(for peerId: PeerId) -> AyuTypingExclusion {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self._data.typingExclusions["\(peerId.toInt64())"] ?? .useDefault
    }

    public func setTypingExclusion(_ value: AyuTypingExclusion, for peerId: PeerId) {
        self.update { data in
            let key = "\(peerId.toInt64())"
            if value == .useDefault {
                data.typingExclusions.removeValue(forKey: key)
            } else {
                data.typingExclusions[key] = value
            }
        }
    }

    public func savingExclusion(for peerId: PeerId) -> AyuSavingExclusion {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self._data.savingExclusions["\(peerId.toInt64())"] ?? .useDefault
    }

    public func setSavingExclusion(_ value: AyuSavingExclusion, for peerId: PeerId) {
        self.update { data in
            let key = "\(peerId.toInt64())"
            if value == .useDefault {
                data.savingExclusions.removeValue(forKey: key)
            } else {
                data.savingExclusions[key] = value
            }
        }
    }

    // MARK: - Shadow Ban

    public func isShadowBanned(_ peerId: PeerId) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self._data.shadowBanIds.contains(peerId.toInt64())
    }

    public func toggleShadowBan(_ peerId: PeerId) {
        let raw = peerId.toInt64()
        self.update { data in
            if let idx = data.shadowBanIds.firstIndex(of: raw) {
                data.shadowBanIds.remove(at: idx)
            } else {
                data.shadowBanIds.append(raw)
            }
        }
    }

    public func removeShadowBan(_ rawId: Int64) {
        self.update { data in
            data.shadowBanIds.removeAll(where: { $0 == rawId })
        }
    }
}
