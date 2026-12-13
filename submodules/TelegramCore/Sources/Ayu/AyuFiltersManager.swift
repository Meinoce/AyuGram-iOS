import Foundation
import Postbox

private struct CompiledRegexEntry {
    let record: AyuRegexFilterRecord
    let regex: NSRegularExpression
}

public final class AyuFiltersManager: @unchecked Sendable {
    public static let shared = AyuFiltersManager()

    private let lock = NSLock()
    private var sharedCompiled: [CompiledRegexEntry] = []
    private var perDialogCompiled: [Int64: [CompiledRegexEntry]] = [:]
    private var exclusionsByDialog: [Int64: Set<String>] = [:]
    private var hiddenMessageIds: Set<String> = []

    private init() {
        self.rebuildCache()
    }

    public func rebuildCache() {
        let all = AyuDatabase.shared.allFilters()
        let exclusions = AyuDatabase.shared.allFilterExclusions()

        var shared: [CompiledRegexEntry] = []
        var byDialog: [Int64: [CompiledRegexEntry]] = [:]

        for filter in all where filter.enabled && !filter.text.isEmpty {
            var options: NSRegularExpression.Options = [.anchorsMatchLines]
            if filter.caseInsensitive {
                options.insert(.caseInsensitive)
            }
            guard let regex = try? NSRegularExpression(pattern: filter.text, options: options) else {
                continue
            }
            let entry = CompiledRegexEntry(record: filter, regex: regex)
            if let did = filter.dialogId {
                byDialog[did, default: []].append(entry)
            } else {
                shared.append(entry)
            }
        }

        var exMap: [Int64: Set<String>] = [:]
        for ex in exclusions {
            exMap[ex.dialogId, default: []].insert(ex.filterId)
        }

        self.lock.lock()
        self.sharedCompiled = shared
        self.perDialogCompiled = byDialog
        self.exclusionsByDialog = exMap
        self.lock.unlock()
    }

    public func hideMessageLocally(_ messageId: MessageId) {
        self.lock.lock()
        self.hiddenMessageIds.insert(Self.messageKey(messageId))
        self.lock.unlock()
    }

    public func isLocallyHidden(_ messageId: MessageId) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.hiddenMessageIds.contains(Self.messageKey(messageId))
    }

    private static func messageKey(_ id: MessageId) -> String {
        return "\(id.peerId.toInt64()):\(id.namespace):\(id.id)"
    }

    public func shouldHideMessage(_ message: Message) -> Bool {
        if self.isLocallyHidden(message.id) {
            return true
        }
        let settings = AyuSettings.shared.data
        guard settings.filtersEnabled else { return false }
        if !message.flags.contains(.Incoming) {
            return false
        }

        // Shadow ban / blocked user filtering
        if let author = message.author, author.id != message.id.peerId {
            if settings.shadowBanIds.contains(author.id.toInt64()) {
                return true
            }
        }
        if let fwdAuthor = message.forwardInfo?.author, settings.shadowBanIds.contains(fwdAuthor.id.toInt64()) {
            return true
        }
        if settings.hideFromBlocked, let author = message.author as? TelegramUser, author.id != message.id.peerId {
            // Check cached blocked flag if available via shadow list or peer flags
            if settings.shadowBanIds.contains(author.id.toInt64()) {
                return true
            }
        }

        let isChannel = message.id.peerId.namespace == Namespaces.Peer.CloudChannel
        if !isChannel && !settings.filtersEnabledInChats {
            return false
        }

        let text = self.extractFilterableText(from: message)
        if text.isEmpty {
            return false
        }

        let dialogId = message.id.peerId.toInt64()
        return self.matchesAnyFilter(text: text, dialogId: dialogId)
    }

    public func matchesAnyFilter(text: String, dialogId: Int64) -> Bool {
        self.lock.lock()
        let perDialog = self.perDialogCompiled[dialogId] ?? []
        let shared = self.sharedCompiled
        let excluded = self.exclusionsByDialog[dialogId] ?? []
        self.lock.unlock()

        let range = NSRange(location: 0, length: (text as NSString).length)
        for entry in perDialog {
            let matched = entry.regex.firstMatch(in: text, options: [], range: range) != nil
            if (!entry.record.reversed && matched) || (entry.record.reversed && !matched) {
                return true
            }
        }
        for entry in shared where !excluded.contains(entry.record.id) {
            let matched = entry.regex.firstMatch(in: text, options: [], range: range) != nil
            if (!entry.record.reversed && matched) || (entry.record.reversed && !matched) {
                return true
            }
        }
        return false
    }

    public func extractFilterableText(from message: Message) -> String {
        var parts: [String] = []
        if !message.text.isEmpty {
            parts.append(message.text)
        }
        for attr in message.attributes {
            if let markup = attr as? ReplyMarkupMessageAttribute {
                for row in markup.rows {
                    for button in row.buttons {
                        parts.append("<button>\(button.title)</button>")
                    }
                }
            }
        }
        var typeCode = 0
        for media in message.media {
            if media is TelegramMediaImage {
                typeCode = 1
            } else if let file = media as? TelegramMediaFile {
                if file.isSticker { typeCode = 13 }
                else if file.isVoice { typeCode = 2 }
                else if file.isInstantVideo { typeCode = 5 }
                else if file.isAnimated { typeCode = 8 }
                else if file.isVideo { typeCode = 3 }
                else { typeCode = 9 }
            }
        }
        parts.append("<type>\(typeCode)</type>")
        return parts.joined(separator: "\n")
    }

    public static func isValidRegex(_ pattern: String) -> Bool {
        guard !pattern.isEmpty else { return false }
        return (try? NSRegularExpression(pattern: pattern, options: [])) != nil
    }

    public static func stripZalgo(_ input: String) -> String {
        guard !input.isEmpty else { return input }
        var result = String()
        result.reserveCapacity(input.count)
        var consecutiveMarks = 0
        for scalar in input.unicodeScalars {
            let v = scalar.value
            let isCombining = (v >= 0x0300 && v <= 0x036F)
                || (v >= 0x1AB0 && v <= 0x1AFF)
                || (v >= 0x1DC0 && v <= 0x1DFF)
                || (v >= 0xFE20 && v <= 0xFE2F)
            if isCombining {
                consecutiveMarks += 1
                if consecutiveMarks <= 2 {
                    result.unicodeScalars.append(scalar)
                }
            } else {
                consecutiveMarks = 0
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    // MARK: - Import / Export

    public func exportFiltersJSON() -> String {
        let filters = AyuDatabase.shared.allFilters()
        let exclusions = AyuDatabase.shared.allFilterExclusions()
        struct ExportPayload: Codable {
            let filters: [AyuRegexFilterRecord]
            let exclusions: [AyuRegexFilterExclusionRecord]
        }
        let payload = ExportPayload(filters: filters, exclusions: exclusions)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(payload),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    @discardableResult
    public func importFiltersJSON(_ jsonString: String) -> Int {
        guard let data = jsonString.data(using: .utf8) else { return 0 }
        struct ImportPayload: Codable {
            let filters: [AyuRegexFilterRecord]
            let exclusions: [AyuRegexFilterExclusionRecord]?
        }
        let decoder = JSONDecoder()
        let payload: ImportPayload
        if let decoded = try? decoder.decode(ImportPayload.self, from: data) {
            payload = decoded
        } else if let legacy = try? decoder.decode([AyuRegexFilterRecord].self, from: data) {
            payload = ImportPayload(filters: legacy, exclusions: nil)
        } else {
            return 0
        }
        var importedIds = Set<String>()
        for filter in payload.filters where !filter.id.isEmpty && Self.isValidRegex(filter.text) {
            if AyuDatabase.shared.upsertFilter(filter) {
                importedIds.insert(filter.id)
            }
        }
        if let exclusions = payload.exclusions {
            AyuDatabase.shared.restoreExclusions(exclusions, importedIds: importedIds)
        }
        self.rebuildCache()
        return importedIds.count
    }
}
