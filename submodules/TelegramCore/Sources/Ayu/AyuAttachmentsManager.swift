import Foundation
import Postbox

public final class AyuAttachmentsManager: @unchecked Sendable {
    public static let shared = AyuAttachmentsManager()

    private let queue = DispatchQueue(label: "com.radolyn.ayugram.attachments", qos: .utility)

    public static var attachmentsDirectoryPath: String {
        return (AyuDatabase.rootDirectoryPath as NSString).appendingPathComponent("SavedAttachments")
    }

    private init() {
        try? FileManager.default.createDirectory(atPath: Self.attachmentsDirectoryPath, withIntermediateDirectories: true, attributes: nil)
    }

    static func archiveType(_ message: Message) -> String {
        for media in message.media {
            if media is TelegramMediaImage { return "photo" }
            if let file = media as? TelegramMediaFile {
                if file.isSticker { return "sticker" }
                if file.isVoice { return "voice" }
                return file.isVideo || file.isInstantVideo || file.isAnimated ? "video" : "file"
            }
        }
        return ""
    }

    public func preserveMediaIfCached(mediaBox: MediaBox, message: Message, accountPeerId: PeerId) -> (mediaPath: String, thumbPath: String, mediaType: String, summary: String) {
        var mediaType = ""
        var summary = ""
        var mediaPath = ""
        var thumbPath = ""

        for media in message.media {
            if let image = media as? TelegramMediaImage {
                mediaType = "photo"
                summary = "Photo"
                if let largest = largestImageRepresentation(image.representations),
                   let sourcePath = mediaBox.completedResourcePath(largest.resource) {
                    mediaPath = self.copyAttachment(from: sourcePath, accountPeerId: accountPeerId, messageId: message.id, ext: "jpg") ?? ""
                }
                if let smallest = smallestImageRepresentation(image.representations),
                   let sourceThumb = mediaBox.completedResourcePath(smallest.resource) {
                    thumbPath = self.copyAttachment(from: sourceThumb, accountPeerId: accountPeerId, messageId: message.id, suffix: "_thumb", ext: "jpg") ?? ""
                }
                break
            } else if let file = media as? TelegramMediaFile {
                if file.isSticker {
                    mediaType = "sticker"
                    summary = TelegramMediaFile.Accessor(file).stickerDisplayText ?? "Sticker"
                } else if file.isVoice {
                    mediaType = "voice"
                    summary = "Voice message"
                } else if file.isInstantVideo {
                    mediaType = "round"
                    summary = "Video message"
                } else if file.isVideo {
                    mediaType = "video"
                    summary = file.fileName ?? "Video"
                } else if file.isAnimated {
                    mediaType = "gif"
                    summary = "GIF"
                } else {
                    mediaType = "file"
                    summary = file.fileName ?? "File"
                }

                if AyuSettings.shared.data.saveAttachments,
                   let sourcePath = mediaBox.completedResourcePath(file.resource) {
                    let ext = (file.fileName as NSString?)?.pathExtension
                    mediaPath = self.copyAttachment(from: sourcePath, accountPeerId: accountPeerId, messageId: message.id, ext: (ext?.isEmpty == false ? ext! : "bin")) ?? ""
                }
                if let thumbRep = smallestImageRepresentation(file.previewRepresentations),
                   let sourceThumb = mediaBox.completedResourcePath(thumbRep.resource) {
                    thumbPath = self.copyAttachment(from: sourceThumb, accountPeerId: accountPeerId, messageId: message.id, suffix: "_thumb", ext: "jpg") ?? ""
                }
                break
            } else if let geo = media as? TelegramMediaMap {
                mediaType = "location"
                summary = geo.venue?.title ?? "Location"
                break
            } else if let contact = media as? TelegramMediaContact {
                mediaType = "contact"
                summary = "\(contact.firstName) \(contact.lastName)".trimmingCharacters(in: .whitespaces)
                break
            } else if let poll = media as? TelegramMediaPoll {
                mediaType = "poll"
                summary = poll.text
                break
            }
        }

        if !mediaPath.isEmpty {
            self.queue.async {
                self.enforceSizeLimit()
            }
        }

        return (mediaPath, thumbPath, mediaType, summary)
    }

    private func copyAttachment(from sourcePath: String, accountPeerId: PeerId, messageId: MessageId, suffix: String = "", ext: String) -> String? {
        guard AyuSettings.shared.data.saveAttachments, FileManager.default.fileExists(atPath: sourcePath) else { return nil }
        try? FileManager.default.createDirectory(atPath: Self.attachmentsDirectoryPath, withIntermediateDirectories: true, attributes: nil)
        let filename = "\(accountPeerId.toInt64())_\(messageId.peerId.toInt64())_\(messageId.id)\(suffix).\(ext)"
        let destPath = (Self.attachmentsDirectoryPath as NSString).appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: destPath) {
            return destPath
        }
        do {
            try FileManager.default.copyItem(atPath: sourcePath, toPath: destPath)
            return destPath
        } catch {
            return nil
        }
    }

    public func totalUsedBytes() -> Int64 {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: Self.attachmentsDirectoryPath) else { return 0 }
        var total: Int64 = 0
        for file in files {
            let full = (Self.attachmentsDirectoryPath as NSString).appendingPathComponent(file)
            if let attrs = try? fm.attributesOfItem(atPath: full),
               let size = attrs[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        return total
    }

    public func clearAllAttachments() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: Self.attachmentsDirectoryPath) else { return }
        for file in files {
            let full = (Self.attachmentsDirectoryPath as NSString).appendingPathComponent(file)
            try? fm.removeItem(atPath: full)
        }
    }

    public func enforceSizeLimit() {
        let limitMB = AyuSettings.shared.data.saveAttachmentsMaxSizeMB
        if limitMB <= 0 { return }
        let limitBytes = Int64(limitMB) * 1024 * 1024

        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: Self.attachmentsDirectoryPath) else { return }
        var items: [(path: String, size: Int64, date: Date)] = []
        var total: Int64 = 0
        for file in files {
            let full = (Self.attachmentsDirectoryPath as NSString).appendingPathComponent(file)
            if let attrs = try? fm.attributesOfItem(atPath: full),
               let size = (attrs[.size] as? NSNumber)?.int64Value {
                let date = (attrs[.modificationDate] as? Date) ?? Date.distantPast
                items.append((full, size, date))
                total += size
            }
        }
        if total <= limitBytes { return }

        items.sort { $0.date < $1.date }
        for item in items {
            if total <= limitBytes { break }
            try? fm.removeItem(atPath: item.path)
            total -= item.size
        }
    }
}
