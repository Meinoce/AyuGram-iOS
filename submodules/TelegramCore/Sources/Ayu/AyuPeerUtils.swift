import Foundation
import Postbox

public struct AyuMessageSnapshot {
    public let id: MessageId
    public let timestamp: Int32
    public let text: String
    public let author: EnginePeer?
    public let editDate: Int32?
    public let views: Int32?
    public let forwardAuthor: EnginePeer?
    public let forwardSignature: String?
    public let forwardSourceMessageId: MessageId?
    public let replyToMessageId: MessageId?
    public let groupingKey: Int64?
    public let mediaSummary: String

    public init(_ engineMessage: EngineMessage) {
        let msg = engineMessage._asMessage()
        self.id = msg.id
        self.timestamp = msg.timestamp
        self.text = msg.text
        self.author = msg.author.map(EnginePeer.init)
        var editTs: Int32?
        var viewCount: Int32?
        var fwdSourceId: MessageId?
        var replyMsgId: MessageId?
        for attr in msg.attributes {
            if let editAttr = attr as? EditedMessageAttribute {
                editTs = editAttr.date
            } else if let viewsAttr = attr as? ViewCountMessageAttribute {
                viewCount = Int32(viewsAttr.count)
            } else if let fwdAttr = attr as? ForwardSourceInfoAttribute {
                fwdSourceId = fwdAttr.messageId
            } else if let replyAttr = attr as? ReplyMessageAttribute {
                replyMsgId = replyAttr.messageId
            }
        }
        self.editDate = editTs
        self.views = viewCount
        self.forwardAuthor = msg.forwardInfo?.author.map(EnginePeer.init)
        self.forwardSignature = msg.forwardInfo?.authorSignature
        self.forwardSourceMessageId = fwdSourceId
        self.replyToMessageId = replyMsgId
        self.groupingKey = msg.groupingKey

        var summary = ""
        for media in msg.media {
            if media is TelegramMediaImage {
                summary = "[Photo]"
                break
            } else if let file = media as? TelegramMediaFile {
                if file.isSticker { summary = TelegramMediaFile.Accessor(file).stickerDisplayText ?? "[Sticker]" }
                else if file.isVoice { summary = "[Voice Message]" }
                else if file.isVideo { summary = "[Video]" }
                else { summary = file.fileName ?? "[File]" }
                break
            }
        }
        self.mediaSummary = summary
    }
}

public struct AyuPeerUtils {
    /// Formats a PeerId according to the selected AyuPeerIdDisplay mode (Bot API or Telegram API).
    public static func formattedPeerId(_ peerId: PeerId, mode: AyuPeerIdDisplay) -> String? {
        guard mode != .hidden else { return nil }
        let rawId = peerId.id._internalGetInt64Value()
        switch mode {
        case .hidden:
            return nil
        case .telegramApi:
            return "\(rawId)"
        case .botApi:
            switch peerId.namespace {
            case Namespaces.Peer.CloudUser:
                return "\(rawId)"
            case Namespaces.Peer.CloudGroup:
                return "-\(rawId)"
            case Namespaces.Peer.CloudChannel:
                return "-100\(rawId)"
            case Namespaces.Peer.SecretChat:
                return "\(rawId)"
            default:
                return "\(peerId.toInt64())"
            }
        }
    }

    /// Estimates an approximate account registration date from standard Telegram user ID ranges.
    /// Returns nil for channels, groups, or out-of-range IDs.
    public static func estimatedCreationDate(peerId: PeerId, languageCode: String) -> String? {
        guard peerId.namespace == Namespaces.Peer.CloudUser else { return nil }
        return self.estimatedCreationDate(userId: peerId.id._internalGetInt64Value(), languageCode: languageCode)
    }

    public static func estimatedCreationDate(userId: Int64, languageCode: String) -> String? {
        guard userId > 0 else { return nil }

        // Reference anchor IDs -> UNIX timestamps (widely documented ID interpolation table used by AyuGram)
        let anchors: [(id: Int64, ts: TimeInterval)] = [
            (2768409, 1383264000),      // Nov 2013
            (7679610, 1388534400),      // Jan 2014
            (11538514, 1391212800),     // Feb 2014
            (15835244, 1393632000),     // Mar 2014
            (23646077, 1396310400),     // Apr 2014
            (38015510, 1398902400),     // May 2014
            (44658367, 1401580800),     // Jun 2014
            (55740774, 1409529600),     // Sep 2014
            (72610574, 1414800000),     // Nov 2014
            (103151531, 1420070400),    // Jan 2015
            (131963906, 1430438400),    // May 2015
            (163541222, 1441065600),    // Sep 2015
            (198537269, 1451606400),    // Jan 2016
            (242000000, 1464739200),    // Jun 2016
            (300000000, 1480550400),    // Dec 2016
            (350000000, 1491004800),    // Apr 2017
            (450000000, 1506816000),    // Oct 2017
            (550000000, 1519862400),    // Mar 2018
            (680000000, 1538352000),    // Oct 2018
            (850000000, 1556668800),    // May 2019
            (1050000000, 1577836800),   // Jan 2020
            (1350000000, 1598918400),   // Sep 2020
            (1700000000, 1617235200),   // Apr 2021
            (2100000000, 1635724800),   // Nov 2021
            (5100000000, 1646092800),   // Mar 2022
            (5500000000, 1661990400),   // Sep 2022
            (5900000000, 1677628800),   // Mar 2023
            (6400000000, 1693526400),   // Sep 2023
            (6900000000, 1709251200),   // Mar 2024
            (7400000000, 1725148800),   // Sep 2024
            (7900000000, 1740787200),   // Mar 2025
            (8400000000, 1756684800)    // Sep 2025
        ]

        let formatter = DateFormatter()
        let isRu = AyuStrings.isRussian(languageCode)
        formatter.locale = Locale(identifier: isRu ? "ru_RU" : "en_US_POSIX")
        formatter.dateFormat = "MM.yyyy"

        if userId <= anchors[0].id {
            let prefix = isRu ? "< " : "< "
            return prefix + formatter.string(from: Date(timeIntervalSince1970: anchors[0].ts))
        }
        if let last = anchors.last, userId >= last.id {
            return "> " + formatter.string(from: Date(timeIntervalSince1970: last.ts))
        }

        for i in 0 ..< (anchors.count - 1) {
            let low = anchors[i]
            let high = anchors[i + 1]
            if userId >= low.id && userId <= high.id {
                let ratio = Double(userId - low.id) / Double(max(1, high.id - low.id))
                let ts = low.ts + ratio * (high.ts - low.ts)
                return "~" + formatter.string(from: Date(timeIntervalSince1970: ts))
            }
        }
        return nil
    }
}
