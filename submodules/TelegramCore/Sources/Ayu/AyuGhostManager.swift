import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi

public enum AyuInteractKind {
    case send
    case reaction
    case poll
}

public final class AyuGhostManager: @unchecked Sendable {
    public static let shared = AyuGhostManager()

    private let lock = NSLock()
    private var offlineWorkItems: [Int64: DispatchWorkItem] = [:]
    private var temporarilyShowingDeletedChats: Set<Int64> = []
    private var temporarilyShowingFilteredChats: Set<Int64> = []

    private init() {}

    public func shouldSendOnline(accountPeerId: PeerId?) -> Bool {
        return AyuSettings.shared.ghostSettings(for: accountPeerId).sendOnlinePackets
    }

    public func shouldSendReadMessages(accountPeerId: PeerId?, peerId: PeerId) -> Bool {
        return AyuSettings.shared.effectiveSendReadMessages(accountPeerId: accountPeerId, chatPeerId: peerId)
    }

    public func shouldSendReadStories(accountPeerId: PeerId?) -> Bool {
        return AyuSettings.shared.ghostSettings(for: accountPeerId).sendReadStories
    }

    public func shouldSendTyping(accountPeerId: PeerId?, peerId: PeerId) -> Bool {
        return AyuSettings.shared.effectiveSendTyping(accountPeerId: accountPeerId, chatPeerId: peerId)
    }

    public func shouldUseScheduledSend(accountPeerId: PeerId?) -> Bool {
        return AyuSettings.shared.ghostSettings(for: accountPeerId).isUseScheduledMessages
    }

    public func shouldSendWithoutSound(accountPeerId: PeerId?) -> Bool {
        return AyuSettings.shared.ghostSettings(for: accountPeerId).shouldSendWithoutSound
    }

    public func scheduledGhostDelaySeconds(mediaByteCount: Int64) -> Int32 {
        if mediaByteCount <= 0 {
            return 12
        }
        let mb = Double(mediaByteCount) / 1024.0 / 1024.0
        return Int32(max(6, Int(ceil(mb * 4.5))))
    }

    public func scheduleOfflineAfterOnlineIfNeeded(network: Network, accountPeerId: PeerId) {
        let ghost = AyuSettings.shared.ghostSettings(for: accountPeerId)
        guard ghost.sendOfflinePacketAfterOnline else { return }

        let key = accountPeerId.toInt64()
        self.lock.lock()
        self.offlineWorkItems[key]?.cancel()
        let work = DispatchWorkItem { [weak network] in
            guard let network else { return }
            let stillEnabled = AyuSettings.shared.ghostSettings(for: accountPeerId).sendOfflinePacketAfterOnline
            guard stillEnabled else { return }
            let _ = network.request(Api.functions.account.updateStatus(offline: .boolTrue)).start()
        }
        self.offlineWorkItems[key] = work
        self.lock.unlock()

        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3.0, execute: work)
    }

    public func sendOfflineNow(network: Network) {
        let _ = network.request(Api.functions.account.updateStatus(offline: .boolTrue)).start()
    }

    public func markReadOnInteractIfNeeded(account: Account, peerId: PeerId, kind: AyuInteractKind) {
        let ghost = AyuSettings.shared.ghostSettings(for: account.peerId)
        let shouldRead: Bool
        switch kind {
        case .send:
            shouldRead = ghost.markReadAfterSend
        case .reaction:
            shouldRead = ghost.markReadAfterReaction
        case .poll:
            shouldRead = ghost.markReadAfterPoll
        }
        guard shouldRead else { return }
        // Only push read state explicitly if normal read receipts were suppressed by Ghost Mode
        guard !self.shouldSendReadMessages(accountPeerId: account.peerId, peerId: peerId) else { return }

        let _ = (account.postbox.transaction { transaction -> MessageId.Id? in
            if let combined = transaction.getCombinedPeerReadState(peerId) {
                for (ns, state) in combined.states where ns == Namespaces.Message.Cloud {
                    if case let .idBased(_, _, maxKnownId, count, markedUnread) = state, count > 0 || markedUnread {
                        return maxKnownId
                    }
                }
            }
            return transaction.getTopPeerMessageIndex(peerId: peerId, namespace: Namespaces.Message.Cloud)?.id.id
        }
        |> mapToSignal { maxId -> Signal<Void, NoError> in
            guard let maxId, maxId > 0 else { return .complete() }
            return self.forceReadOnServer(account: account, peerId: peerId, maxId: maxId)
        }).start()
    }

    public func forceReadOnServer(account: Account, peerId: PeerId, maxId: Int32) -> Signal<Void, NoError> {
        return account.postbox.transaction { transaction -> Signal<Void, NoError> in
            guard let peer = transaction.getPeer(peerId), let inputPeer = apiInputPeer(peer) else {
                return .complete()
            }
            switch inputPeer {
            case let .inputPeerChannel(data):
                return account.network.request(Api.functions.channels.readHistory(channel: .inputChannel(.init(channelId: data.channelId, accessHash: data.accessHash)), maxId: maxId))
                |> `catch` { _ in Signal<Api.Bool, NoError>.single(.boolFalse) }
                |> mapToSignal { _ in .complete() }
            default:
                return account.network.request(Api.functions.messages.readHistory(peer: inputPeer, maxId: maxId))
                |> map(Optional.init)
                |> `catch` { _ in Signal<Api.messages.AffectedMessages?, NoError>.single(nil) }
                |> mapToSignal { result in
                    if let result, case let .affectedMessages(affected) = result {
                        account.stateManager.addUpdateGroups([.updatePts(pts: affected.pts, ptsCount: affected.ptsCount)])
                    }
                    return .complete()
                }
            }
        }
        |> switchToLatest
    }

    // MARK: - Per-Chat Filtered Toggle

    public func isShowingFilteredMessages(for peerId: PeerId) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.temporarilyShowingFilteredChats.contains(peerId.toInt64())
    }

    public func toggleShowingFilteredMessages(for peerId: PeerId) {
        let raw = peerId.toInt64()
        self.lock.lock()
        if self.temporarilyShowingFilteredChats.contains(raw) {
            self.temporarilyShowingFilteredChats.remove(raw)
        } else {
            self.temporarilyShowingFilteredChats.insert(raw)
        }
        self.lock.unlock()
    }

    // MARK: - Spy Read / Online Recording

    public func recordLocalOnlineFromActivity(peerId: PeerId, timestamp: Int32) {
        guard AyuSettings.shared.data.saveLocalOnline else { return }
        AyuDatabase.shared.recordSpyLocalOnline(peerId: peerId.toInt64(), date: timestamp)
    }

    public func recordOutgoingReadMark(accountPeerId: PeerId, peerId: PeerId, maxReadId: Int32) {
        guard AyuSettings.shared.data.saveReadMarks else { return }
        let now = Int32(Date().timeIntervalSince1970)
        AyuDatabase.shared.recordSpyReadMark(userId: accountPeerId.toInt64(), dialogId: peerId.toInt64(), messageId: maxReadId, readDate: now)
    }
}
