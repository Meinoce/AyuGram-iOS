import Foundation
import Postbox
import SwiftSignalKit

public enum AyuMessagesInterceptor {
    private static let activity = ValuePipe<(PeerId, MessageId, Bool)>()

    public static var incomingChanges: Signal<(PeerId, MessageId, Bool), NoError> {
        return self.activity.signal()
    }

    private static func report(_ message: Message, accountPeerId: PeerId, deleted: Bool) {
        guard message.id.peerId.namespace == Namespaces.Peer.CloudUser, message.id.peerId != accountPeerId,
              message.flags.contains(.Incoming), message.id.namespace == Namespaces.Message.Cloud else { return }
        self.activity.putNext((accountPeerId, message.id, deleted))
    }

    public static func shouldSaveForPeer(transaction: Transaction, peerId: PeerId) -> Bool {
        let settings = AyuSettings.shared.data
        let exclusion = AyuSettings.shared.savingExclusion(for: peerId)
        if exclusion == .neverSave {
            return false
        }
        if exclusion == .alwaysSave {
            return true
        }
        if settings.savingMode == .onlySelected {
            return false
        }

        guard let peer = transaction.getPeer(peerId) else {
            return false
        }

        if let user = peer as? TelegramUser {
            if user.botInfo != nil {
                return settings.saveForBots
            }
            return settings.saveInPrivateChats
        } else if peer is TelegramSecretChat {
            return settings.saveInPrivateChats
        } else if peer is TelegramGroup {
            return settings.saveInPrivateGroups
        } else if let channel = peer as? TelegramChannel {
            let isPublic = !(channel.username?.isEmpty ?? true) || !channel.usernames.isEmpty
            switch channel.info {
            case .broadcast:
                return isPublic ? settings.saveInPublicChannels : settings.saveInPrivateChannels
            case .group:
                return isPublic ? settings.saveInPublicGroups : settings.saveInPrivateGroups
            }
        }
        return false
    }

    public static func recordDeletedMessages(
        transaction: Transaction,
        mediaBox: MediaBox,
        accountPeerId: PeerId,
        ids: [MessageId]
    ) {
        let settings = AyuSettings.shared.data
        guard settings.saveDeletedMessages else { return }

        let now = Int32(Date().timeIntervalSince1970)
        let uid = accountPeerId.toInt64()

        for id in ids {
            guard id.namespace == Namespaces.Message.Cloud || id.namespace == Namespaces.Message.SecretIncoming else {
                continue
            }
            guard let message = transaction.getMessage(id) else {
                continue
            }
            guard self.shouldSaveForPeer(transaction: transaction, peerId: id.peerId) else {
                continue
            }
            if message.media.contains(where: { $0 is TelegramMediaAction }) {
                continue
            }

            let mediaInfo = AyuAttachmentsManager.shared.preserveMediaIfCached(mediaBox: mediaBox, message: message, accountPeerId: accountPeerId)
            if message.text.isEmpty && mediaInfo.mediaType.isEmpty {
                continue
            }

            var editDate: Int32 = 0
            var views: Int32 = 0
            var entitiesJson = "[]"
            var replyToMsgId: Int32 = 0

            for attr in message.attributes {
                if let edited = attr as? EditedMessageAttribute {
                    editDate = edited.date
                } else if let vc = attr as? ViewCountMessageAttribute {
                    views = Int32(clamping: vc.count)
                } else if let te = attr as? TextEntitiesMessageAttribute,
                          let data = try? JSONEncoder().encode(te.entities),
                          let str = String(data: data, encoding: .utf8) {
                    entitiesJson = str
                } else if let reply = attr as? ReplyMessageAttribute {
                    replyToMsgId = reply.messageId.id
                }
            }

            let authorName = message.author?.debugDisplayTitle ?? message.peers[id.peerId]?.debugDisplayTitle ?? ""
            let forwardAuthor = message.forwardInfo?.author?.debugDisplayTitle ?? message.forwardInfo?.authorSignature ?? ""

            let record = AyuDeletedMessageRecord(
                userId: uid,
                dialogId: id.peerId.toInt64(),
                peerId: id.peerId.toInt64(),
                fromId: message.author?.id.toInt64() ?? 0,
                authorName: authorName,
                topicId: message.threadId ?? 0,
                messageId: id.id,
                groupedId: message.groupingKey ?? 0,
                date: message.timestamp,
                editDate: editDate,
                views: views,
                isIncoming: message.flags.contains(.Incoming),
                text: message.text,
                entitiesJson: entitiesJson,
                mediaType: mediaInfo.mediaType,
                mediaSummary: mediaInfo.summary,
                localMediaPath: mediaInfo.mediaPath,
                localThumbPath: mediaInfo.thumbPath,
                forwardAuthor: forwardAuthor,
                replyToMessageId: replyToMsgId,
                entityCreateDate: now
            )
            if AyuDatabase.shared.addDeletedMessage(record) {
                self.report(message, accountPeerId: accountPeerId, deleted: true)
            }
        }
    }

    public static func recordEditedMessage(
        transaction: Transaction,
        accountPeerId: PeerId,
        previousMessage: Message,
        updatedMessage: StoreMessage
    ) {
        let settings = AyuSettings.shared.data
        guard settings.saveMessagesHistory else { return }
        guard previousMessage.id.namespace == Namespaces.Message.Cloud else { return }
        guard self.shouldSaveForPeer(transaction: transaction, peerId: previousMessage.id.peerId) else {
            return
        }

        let newText = updatedMessage.text
        if previousMessage.text == newText && previousMessage.media.count == updatedMessage.media.count {
            return
        }

        var entitiesJson = "[]"
        var prevEditDate = previousMessage.timestamp
        for attr in previousMessage.attributes {
            if let te = attr as? TextEntitiesMessageAttribute,
               let data = try? JSONEncoder().encode(te.entities),
               let str = String(data: data, encoding: .utf8) {
                entitiesJson = str
            } else if let edited = attr as? EditedMessageAttribute {
                prevEditDate = edited.date
            }
        }

        var mediaSummary = ""
        for media in previousMessage.media {
            if media is TelegramMediaImage {
                mediaSummary = "Photo"
            } else if let file = media as? TelegramMediaFile {
                mediaSummary = file.fileName ?? "Media"
            }
        }

        if previousMessage.text.isEmpty && mediaSummary.isEmpty {
            return
        }

        let authorName = previousMessage.author?.debugDisplayTitle ?? previousMessage.peers[previousMessage.id.peerId]?.debugDisplayTitle ?? ""
        let record = AyuEditedMessageRecord(
            userId: accountPeerId.toInt64(),
            dialogId: previousMessage.id.peerId.toInt64(),
            messageId: previousMessage.id.id,
            fromId: previousMessage.author?.id.toInt64() ?? 0,
            authorName: authorName,
            date: previousMessage.timestamp,
            editDate: prevEditDate,
            text: previousMessage.text,
            entitiesJson: entitiesJson,
            mediaSummary: mediaSummary,
            entityCreateDate: Int32(Date().timeIntervalSince1970)
        )
        if AyuDatabase.shared.addEditedMessage(record) {
            self.report(previousMessage, accountPeerId: accountPeerId, deleted: false)
        }
    }
}
