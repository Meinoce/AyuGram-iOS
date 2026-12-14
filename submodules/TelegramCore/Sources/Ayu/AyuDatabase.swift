import Foundation
import Postbox
import SwiftSignalKit

public struct AyuDeletedMessageRecord: Codable, Equatable {
    public var fakeId: Int64
    public var userId: Int64
    public var dialogId: Int64
    public var peerId: Int64
    public var fromId: Int64
    public var authorName: String
    public var topicId: Int64
    public var messageId: Int32
    public var groupedId: Int64
    public var date: Int32
    public var editDate: Int32
    public var views: Int32
    public var isIncoming: Bool
    public var text: String
    public var entitiesJson: String
    public var mediaType: String
    public var mediaSummary: String
    public var localMediaPath: String
    public var localThumbPath: String
    public var forwardAuthor: String
    public var replyToMessageId: Int32
    public var entityCreateDate: Int32

    public init(
        fakeId: Int64 = 0,
        userId: Int64,
        dialogId: Int64,
        peerId: Int64,
        fromId: Int64,
        authorName: String,
        topicId: Int64 = 0,
        messageId: Int32,
        groupedId: Int64 = 0,
        date: Int32,
        editDate: Int32 = 0,
        views: Int32 = 0,
        isIncoming: Bool,
        text: String,
        entitiesJson: String = "[]",
        mediaType: String = "",
        mediaSummary: String = "",
        localMediaPath: String = "",
        localThumbPath: String = "",
        forwardAuthor: String = "",
        replyToMessageId: Int32 = 0,
        entityCreateDate: Int32 = Int32(Date().timeIntervalSince1970)
    ) {
        self.fakeId = fakeId
        self.userId = userId
        self.dialogId = dialogId
        self.peerId = peerId
        self.fromId = fromId
        self.authorName = authorName
        self.topicId = topicId
        self.messageId = messageId
        self.groupedId = groupedId
        self.date = date
        self.editDate = editDate
        self.views = views
        self.isIncoming = isIncoming
        self.text = text
        self.entitiesJson = entitiesJson
        self.mediaType = mediaType
        self.mediaSummary = mediaSummary
        self.localMediaPath = localMediaPath
        self.localThumbPath = localThumbPath
        self.forwardAuthor = forwardAuthor
        self.replyToMessageId = replyToMessageId
        self.entityCreateDate = entityCreateDate
    }
}

public struct AyuEditedMessageRecord: Codable, Equatable {
    public var fakeId: Int64
    public var userId: Int64
    public var dialogId: Int64
    public var messageId: Int32
    public var fromId: Int64
    public var authorName: String
    public var date: Int32
    public var editDate: Int32
    public var text: String
    public var entitiesJson: String
    public var mediaSummary: String
    public var entityCreateDate: Int32

    public init(
        fakeId: Int64 = 0,
        userId: Int64,
        dialogId: Int64,
        messageId: Int32,
        fromId: Int64,
        authorName: String,
        date: Int32,
        editDate: Int32,
        text: String,
        entitiesJson: String = "[]",
        mediaSummary: String = "",
        entityCreateDate: Int32 = Int32(Date().timeIntervalSince1970)
    ) {
        self.fakeId = fakeId
        self.userId = userId
        self.dialogId = dialogId
        self.messageId = messageId
        self.fromId = fromId
        self.authorName = authorName
        self.date = date
        self.editDate = editDate
        self.text = text
        self.entitiesJson = entitiesJson
        self.mediaSummary = mediaSummary
        self.entityCreateDate = entityCreateDate
    }
}

public struct AyuRegexFilterRecord: Codable, Equatable {
    public var id: String
    public var text: String
    public var enabled: Bool
    public var reversed: Bool
    public var caseInsensitive: Bool
    public var dialogId: Int64?

    public init(
        id: String = UUID().uuidString,
        text: String,
        enabled: Bool = true,
        reversed: Bool = false,
        caseInsensitive: Bool = true,
        dialogId: Int64? = nil
    ) {
        self.id = id
        self.text = text
        self.enabled = enabled
        self.reversed = reversed
        self.caseInsensitive = caseInsensitive
        self.dialogId = dialogId
    }
}

public struct AyuRegexFilterExclusionRecord: Codable, Equatable {
    public var dialogId: Int64
    public var filterId: String

    public init(dialogId: Int64, filterId: String) {
        self.dialogId = dialogId
        self.filterId = filterId
    }
}

public struct AyuDatabaseExportBundle: Codable {
    public var version: Int = 1
    public var deletedMessages: [AyuDeletedMessageRecord]
    public var editedMessages: [AyuEditedMessageRecord]
    public var regexFilters: [AyuRegexFilterRecord]
    public var filterExclusions: [AyuRegexFilterExclusionRecord]
}

public final class AyuDatabase: @unchecked Sendable {
    public static let shared = AyuDatabase()

    private let db: AyuSqliteDatabase?
    private let lock = NSLock()
    private var deletedMessageIdCache: [String: Set<Int32>] = [:]
    private let eventsPipe = ValuePipe<Void>()

    public static var rootDirectoryPath: String {
        let docs = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
        return (docs as NSString).appendingPathComponent("AyuGram")
    }

    public static var databaseFilePath: String {
        return (self.rootDirectoryPath as NSString).appendingPathComponent("ayudata.db")
    }

    public var changes: Signal<Void, NoError> {
        return self.eventsPipe.signal()
    }

    private init() {
        self.db = AyuSqliteDatabase(path: Self.databaseFilePath)
        self.createTables()
        if let db = self.db {
            db.setWALEnabled(AyuSettings.shared.data.walMode)
        }
        self.loadDeletedIdCache()
    }

    public func setWALEnabled(_ enabled: Bool) {
        self.db?.setWALEnabled(enabled)
    }

    private func createTables() {
        guard let db = self.db else { return }
        _ = db.execute("""
            CREATE TABLE IF NOT EXISTS DeletedMessage (
                fakeId INTEGER PRIMARY KEY AUTOINCREMENT,
                userId INTEGER NOT NULL,
                dialogId INTEGER NOT NULL,
                peerId INTEGER NOT NULL,
                fromId INTEGER NOT NULL,
                authorName TEXT NOT NULL,
                topicId INTEGER NOT NULL DEFAULT 0,
                messageId INTEGER NOT NULL,
                groupedId INTEGER NOT NULL DEFAULT 0,
                date INTEGER NOT NULL,
                editDate INTEGER NOT NULL DEFAULT 0,
                views INTEGER NOT NULL DEFAULT 0,
                isIncoming INTEGER NOT NULL DEFAULT 1,
                text TEXT NOT NULL,
                entitiesJson TEXT NOT NULL DEFAULT '[]',
                mediaType TEXT NOT NULL DEFAULT '',
                mediaSummary TEXT NOT NULL DEFAULT '',
                localMediaPath TEXT NOT NULL DEFAULT '',
                localThumbPath TEXT NOT NULL DEFAULT '',
                forwardAuthor TEXT NOT NULL DEFAULT '',
                replyToMessageId INTEGER NOT NULL DEFAULT 0,
                entityCreateDate INTEGER NOT NULL
            );
        """)
        _ = db.execute("CREATE INDEX IF NOT EXISTS idx_deleted_window ON DeletedMessage(userId, dialogId, messageId);")
        _ = db.execute("CREATE INDEX IF NOT EXISTS idx_deleted_lookup ON DeletedMessage(userId, dialogId, topicId, messageId);")

        _ = db.execute("""
            CREATE TABLE IF NOT EXISTS EditedMessage (
                fakeId INTEGER PRIMARY KEY AUTOINCREMENT,
                userId INTEGER NOT NULL,
                dialogId INTEGER NOT NULL,
                messageId INTEGER NOT NULL,
                fromId INTEGER NOT NULL,
                authorName TEXT NOT NULL,
                date INTEGER NOT NULL,
                editDate INTEGER NOT NULL,
                text TEXT NOT NULL,
                entitiesJson TEXT NOT NULL DEFAULT '[]',
                mediaSummary TEXT NOT NULL DEFAULT '',
                entityCreateDate INTEGER NOT NULL
            );
        """)
        _ = db.execute("CREATE INDEX IF NOT EXISTS idx_edited_lookup ON EditedMessage(userId, dialogId, messageId);")

        _ = db.execute("""
            CREATE TABLE IF NOT EXISTS RegexFilter (
                id TEXT PRIMARY KEY,
                text TEXT NOT NULL,
                enabled INTEGER NOT NULL DEFAULT 1,
                reversed INTEGER NOT NULL DEFAULT 0,
                caseInsensitive INTEGER NOT NULL DEFAULT 1,
                dialogId INTEGER
            );
        """)

        _ = db.execute("""
            CREATE TABLE IF NOT EXISTS RegexFilterExclusion (
                fakeId INTEGER PRIMARY KEY AUTOINCREMENT,
                dialogId INTEGER NOT NULL,
                filterId TEXT NOT NULL,
                UNIQUE(dialogId, filterId)
            );
        """)

        _ = db.execute("""
            CREATE TABLE IF NOT EXISTS SpyMessageRead (
                userId INTEGER NOT NULL,
                dialogId INTEGER NOT NULL,
                messageId INTEGER NOT NULL,
                readDate INTEGER NOT NULL,
                PRIMARY KEY(userId, dialogId, messageId)
            );
        """)

        _ = db.execute("""
            CREATE TABLE IF NOT EXISTS SpyLocalOnline (
                peerId INTEGER PRIMARY KEY,
                lastSeenDate INTEGER NOT NULL
            );
        """)
    }

    private func loadDeletedIdCache() {
        guard let db = self.db else { return }
        let rows = db.query("SELECT userId, dialogId, messageId FROM DeletedMessage")
        self.lock.lock()
        self.deletedMessageIdCache.removeAll()
        for row in rows {
            if case let .int64(uid) = row["userId"],
               case let .int64(did) = row["dialogId"],
               case let .int64(mid) = row["messageId"] {
                let key = "\(uid):\(did)"
                var set = self.deletedMessageIdCache[key] ?? Set<Int32>()
                set.insert(Int32(clamping: mid))
                self.deletedMessageIdCache[key] = set
            }
        }
        self.lock.unlock()
    }

    // MARK: - Deleted Messages

    public func isDeletedMessage(userId: Int64, dialogId: Int64, messageId: Int32) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.deletedMessageIdCache["\(userId):\(dialogId)"]?.contains(messageId) ?? false
    }

    @discardableResult
    public func addDeletedMessage(_ record: AyuDeletedMessageRecord) -> Bool {
        guard let db = self.db else { return false }
        let exists = (db.scalarInt64(
            "SELECT COUNT(*) FROM DeletedMessage WHERE userId = ? AND dialogId = ? AND messageId = ?;",
            bindings: [.int64(record.userId), .int64(record.dialogId), .int64(Int64(record.messageId))]
        ) ?? 0) > 0
        if exists { return false }

        guard db.execute("""
            INSERT INTO DeletedMessage (
                userId, dialogId, peerId, fromId, authorName, topicId, messageId, groupedId,
                date, editDate, views, isIncoming, text, entitiesJson, mediaType, mediaSummary,
                localMediaPath, localThumbPath, forwardAuthor, replyToMessageId, entityCreateDate
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, bindings: [
            .int64(record.userId),
            .int64(record.dialogId),
            .int64(record.peerId),
            .int64(record.fromId),
            .text(record.authorName),
            .int64(record.topicId),
            .int64(Int64(record.messageId)),
            .int64(record.groupedId),
            .int64(Int64(record.date)),
            .int64(Int64(record.editDate)),
            .int64(Int64(record.views)),
            .int64(record.isIncoming ? 1 : 0),
            .text(record.text),
            .text(record.entitiesJson),
            .text(record.mediaType),
            .text(record.mediaSummary),
            .text(record.localMediaPath),
            .text(record.localThumbPath),
            .text(record.forwardAuthor),
            .int64(Int64(record.replyToMessageId)),
            .int64(Int64(record.entityCreateDate))
        ]) else { return false }

        self.lock.lock()
        let key = "\(record.userId):\(record.dialogId)"
        var set = self.deletedMessageIdCache[key] ?? Set<Int32>()
        set.insert(record.messageId)
        self.deletedMessageIdCache[key] = set
        self.lock.unlock()
        self.invalidateHistory()
        self.eventsPipe.putNext(Void())
        return true
    }

    public func deletedMessages(userId: Int64, dialogId: Int64, searchQuery: String = "", limit: Int = 200) -> [AyuDeletedMessageRecord] {
        guard let db = self.db else { return [] }
        let rows: [[String: AyuSqliteValue]]
        if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rows = db.query(
                "SELECT * FROM DeletedMessage WHERE userId = ? AND dialogId = ? ORDER BY date DESC, messageId DESC LIMIT ?;",
                bindings: [.int64(userId), .int64(dialogId), .int64(Int64(limit))]
            )
        } else {
            let pattern = "%\(searchQuery)%"
            rows = db.query(
                "SELECT * FROM DeletedMessage WHERE userId = ? AND dialogId = ? AND (text LIKE ? OR authorName LIKE ?) ORDER BY date DESC, messageId DESC LIMIT ?;",
                bindings: [.int64(userId), .int64(dialogId), .text(pattern), .text(pattern), .int64(Int64(limit))]
            )
        }
        return rows.compactMap(Self.parseDeletedMessage)
    }

    private var historyGeneration: UInt64 = 0

    private func invalidateHistory() {
        self.lock.lock()
        self.historyGeneration &+= 1
        self.lock.unlock()
    }

    public var historyVersion: UInt64 {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.historyGeneration
    }

    // Read just the range represented by this history window, never one query per bubble.
    public func historySnapshots(userId: Int64, dialogId: Int64, lower: Int32, upper: Int32, deletions: Bool, revisions: Bool) -> ([AyuDeletedMessageRecord], [AyuEditedMessageRecord]) {
        guard let db = self.db, lower <= upper else { return ([], []) }
        let bindings: [AyuSqliteValue] = [.int64(userId), .int64(dialogId), .int64(Int64(lower)), .int64(Int64(upper))]
        let deleted = deletions ? db.query(
            "SELECT * FROM DeletedMessage WHERE userId = ? AND dialogId = ? AND messageId BETWEEN ? AND ? ORDER BY messageId DESC LIMIT 500;",
            bindings: bindings
        ).compactMap(Self.parseDeletedMessage) : []
        let edited = revisions ? db.query(
            "SELECT * FROM EditedMessage WHERE userId = ? AND dialogId = ? AND messageId BETWEEN ? AND ? ORDER BY messageId DESC, fakeId DESC LIMIT 500;",
            bindings: bindings
        ).compactMap(Self.parseEditedMessage) : []
        return (deleted, edited)
    }

    public func deletedMessagesCount(userId: Int64, dialogId: Int64) -> Int {
        guard let db = self.db else { return 0 }
        return Int(db.scalarInt64(
            "SELECT COUNT(*) FROM DeletedMessage WHERE userId = ? AND dialogId = ?;",
            bindings: [.int64(userId), .int64(dialogId)]
        ) ?? 0)
    }

    public func clearDeletedMessages(userId: Int64, dialogId: Int64) {
        guard let db = self.db else { return }
        _ = db.execute("DELETE FROM DeletedMessage WHERE userId = ? AND dialogId = ?;", bindings: [.int64(userId), .int64(dialogId)])
        self.lock.lock()
        self.deletedMessageIdCache.removeValue(forKey: "\(userId):\(dialogId)")
        self.lock.unlock()
        self.invalidateHistory()
        self.eventsPipe.putNext(Void())
    }

    public func allDeletedDialogsSummary(userId: Int64) -> [(dialogId: Int64, count: Int, latestDate: Int32)] {
        guard let db = self.db else { return [] }
        let rows = db.query(
            "SELECT dialogId, COUNT(*) as cnt, MAX(date) as maxDate FROM DeletedMessage WHERE userId = ? GROUP BY dialogId ORDER BY maxDate DESC;",
            bindings: [.int64(userId)]
        )
        return rows.compactMap { row in
            guard case let .int64(did) = row["dialogId"],
                  case let .int64(cnt) = row["cnt"],
                  case let .int64(maxDate) = row["maxDate"] else { return nil }
            return (did, Int(cnt), Int32(clamping: maxDate))
        }
    }

    // MARK: - Edited Messages

    @discardableResult
    public func addEditedMessage(_ record: AyuEditedMessageRecord) -> Bool {
        guard let db = self.db else { return false }
        // Avoid duplicate consecutive identical revision
        let lastRows = db.query(
            "SELECT text, mediaSummary FROM EditedMessage WHERE userId = ? AND dialogId = ? AND messageId = ? ORDER BY fakeId DESC LIMIT 1;",
            bindings: [.int64(record.userId), .int64(record.dialogId), .int64(Int64(record.messageId))]
        )
        if let last = lastRows.first,
           case let .text(lastText) = last["text"],
           case let .text(lastMedia) = last["mediaSummary"],
           lastText == record.text && lastMedia == record.mediaSummary {
            return false
        }

        guard db.execute("""
            INSERT INTO EditedMessage (
                userId, dialogId, messageId, fromId, authorName, date, editDate, text, entitiesJson, mediaSummary, entityCreateDate
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, bindings: [
            .int64(record.userId),
            .int64(record.dialogId),
            .int64(Int64(record.messageId)),
            .int64(record.fromId),
            .text(record.authorName),
            .int64(Int64(record.date)),
            .int64(Int64(record.editDate)),
            .text(record.text),
            .text(record.entitiesJson),
            .text(record.mediaSummary),
            .int64(Int64(record.entityCreateDate))
        ]) else { return false }
        self.invalidateHistory()
        self.eventsPipe.putNext(Void())
        return true
    }

    public func recentEdits(user: Int64, chat: Int64) -> [AyuEditedMessageRecord] {
        let rows = db?.query("SELECT * FROM EditedMessage WHERE userId=? AND dialogId=? ORDER BY fakeId DESC LIMIT 2000", bindings: [.int64(user), .int64(chat)]) ?? []
        return rows.compactMap(Self.parseEditedMessage)
    }

    // -1 keeps the current unlimited policy, 0 disables future copies.
    public static func retention(user: Int64, chat: Int64) -> [Int] {
        let value = UserDefaults.standard.array(forKey: "ayu.days.\(user).\(chat)") as? [Int]
        return value?.count == 4 ? value! : [-1, -1, -1, -1]
    }

    public static func slot(_ type: String) -> Int {
        switch type {
        case "photo", "sticker": return 1
        case "video", "round", "gif": return 2
        case "voice", "file": return 3
        default: return 0
        }
    }

    public func sweep(user: Int64) {
        let prefix = "ayu.days.\(user)."
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            if let chat = Int64(key.dropFirst(prefix.count)) {
                _ = retentionPlan(user: user, chat: chat, days: Self.retention(user: user, chat: chat), apply: true)
            }
        }
    }

    public func retentionPlan(user: Int64, chat: Int64, days: [Int], apply: Bool) -> String {
        guard days.count == 4, let db else { return "Архив недоступен" }
        let args: [AyuSqliteValue] = [.int64(user), .int64(chat)]
        let now = Int64(Date().timeIntervalSince1970)
        var earliest: Int64?
        var count = 0
        var bytes: Int64 = 0
        var errors = 0
        let folder = URL(fileURLWithPath: AyuAttachmentsManager.attachmentsDirectoryPath).standardizedFileURL.path
        for table in ["DeletedMessage", "EditedMessage"] {
            let columns = table == "DeletedMessage" ? ",mediaType,localMediaPath,localThumbPath" : ""
            for row in db.query("SELECT fakeId,messageId,entityCreateDate\(columns) FROM \(table) WHERE userId=? AND dialogId=?", bindings: args) {
                let limit = days[Self.slot(Self.text(row, "mediaType"))]
                guard limit >= 0 else { continue }
                let expires = Self.int64(row, "entityCreateDate") + Int64(limit) * 86400
                if expires > now {
                    earliest = min(earliest ?? expires, expires)
                    continue
                }
                count += 1
                let base = "\(user)_\(chat)_\(Self.int64(row, "messageId"))"
                var failed = false
                for field in ["localMediaPath", "localThumbPath"] {
                    let path = Self.text(row, field)
                    guard !path.isEmpty else { continue }
                    let name = (path as NSString).lastPathComponent
                    guard name.hasPrefix(base + ".") || name.hasPrefix(base + "_thumb.") else { continue }
                    let target = (folder as NSString).appendingPathComponent(name)
                    if let attrs = try? FileManager.default.attributesOfItem(atPath: target) {
                        bytes += (attrs[.size] as? NSNumber)?.int64Value ?? 0
                        if apply {
                            do { try FileManager.default.removeItem(atPath: target) }
                            catch { failed = true }
                        }
                    }
                }
                if apply && (failed || !db.execute("DELETE FROM \(table) WHERE userId=? AND dialogId=? AND fakeId=?", bindings: args + [.int64(Self.int64(row, "fakeId"))])) {
                    errors += 1
                }
            }
        }
        if apply && count > 0 {
            self.loadDeletedIdCache()
            self.invalidateHistory()
            self.eventsPipe.putNext(Void())
        }
        let next = earliest.map { DateFormatter.localizedString(from: Date(timeIntervalSince1970: Double($0)), dateStyle: .short, timeStyle: .short) } ?? "—"
        return "Записей к очистке — \(count), вложения — \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)). Следующий срок — \(next). Ошибок — \(errors)."
    }

    public func editedMessages(userId: Int64, dialogId: Int64, messageId: Int32) -> [AyuEditedMessageRecord] {
        guard let db = self.db else { return [] }
        let rows = db.query(
            "SELECT * FROM EditedMessage WHERE userId = ? AND dialogId = ? AND messageId = ? ORDER BY fakeId DESC;",
            bindings: [.int64(userId), .int64(dialogId), .int64(Int64(messageId))]
        )
        return rows.compactMap(Self.parseEditedMessage)
    }

    public func hasRevisions(userId: Int64, dialogId: Int64, messageId: Int32) -> Bool {
        guard let db = self.db else { return false }
        return (db.scalarInt64(
            "SELECT COUNT(*) FROM EditedMessage WHERE userId = ? AND dialogId = ? AND messageId = ?;",
            bindings: [.int64(userId), .int64(dialogId), .int64(Int64(messageId))]
        ) ?? 0) > 0
    }

    // MARK: - Regex Filters

    public func allFilters() -> [AyuRegexFilterRecord] {
        guard let db = self.db else { return [] }
        let rows = db.query("SELECT * FROM RegexFilter ORDER BY rowid ASC;")
        return rows.compactMap(Self.parseFilter)
    }

    public func sharedFilters() -> [AyuRegexFilterRecord] {
        guard let db = self.db else { return [] }
        let rows = db.query("SELECT * FROM RegexFilter WHERE dialogId IS NULL ORDER BY rowid ASC;")
        return rows.compactMap(Self.parseFilter)
    }

    public func filters(for dialogId: Int64) -> [AyuRegexFilterRecord] {
        guard let db = self.db else { return [] }
        let rows = db.query("SELECT * FROM RegexFilter WHERE dialogId = ? ORDER BY rowid ASC;", bindings: [.int64(dialogId)])
        return rows.compactMap(Self.parseFilter)
    }

    public func perDialogFilterIds() -> [Int64] {
        guard let db = self.db else { return [] }
        let rows = db.query("SELECT DISTINCT dialogId FROM RegexFilter WHERE dialogId IS NOT NULL UNION SELECT DISTINCT dialogId FROM RegexFilterExclusion;")
        return rows.compactMap { row in
            if case let .int64(did) = row["dialogId"] { return did }
            return nil
        }
    }

    @discardableResult
    public func upsertFilter(_ filter: AyuRegexFilterRecord) -> Bool {
        guard let db = self.db else { return false }
        let dialogBinding: AyuSqliteValue = filter.dialogId.map { .int64($0) } ?? .null
        guard db.execute("""
            INSERT INTO RegexFilter (id, text, enabled, reversed, caseInsensitive, dialogId)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                text = excluded.text,
                enabled = excluded.enabled,
                reversed = excluded.reversed,
                caseInsensitive = excluded.caseInsensitive,
                dialogId = excluded.dialogId;
        """, bindings: [
            .text(filter.id),
            .text(filter.text),
            .int64(filter.enabled ? 1 : 0),
            .int64(filter.reversed ? 1 : 0),
            .int64(filter.caseInsensitive ? 1 : 0),
            dialogBinding
        ]) else { return false }
        self.eventsPipe.putNext(Void())
        return true
    }

    func restoreExclusions(_ exclusions: [AyuRegexFilterExclusionRecord], importedIds: Set<String>) {
        guard let db = self.db else { return }
        for item in exclusions where importedIds.contains(item.filterId) {
            _ = db.execute("INSERT OR IGNORE INTO RegexFilterExclusion (dialogId, filterId) VALUES (?, ?);", bindings: [.int64(item.dialogId), .text(item.filterId)])
        }
        self.eventsPipe.putNext(Void())
    }

    public func deleteFilter(id: String) {
        guard let db = self.db else { return }
        _ = db.execute("DELETE FROM RegexFilter WHERE id = ?;", bindings: [.text(id)])
        _ = db.execute("DELETE FROM RegexFilterExclusion WHERE filterId = ?;", bindings: [.text(id)])
        self.eventsPipe.putNext(Void())
    }

    public func deleteAllFilters() {
        guard let db = self.db else { return }
        _ = db.execute("DELETE FROM RegexFilter;")
        _ = db.execute("DELETE FROM RegexFilterExclusion;")
        self.eventsPipe.putNext(Void())
    }

    public func allFilterExclusions() -> [AyuRegexFilterExclusionRecord] {
        guard let db = self.db else { return [] }
        let rows = db.query("SELECT dialogId, filterId FROM RegexFilterExclusion;")
        return rows.compactMap { row in
            guard case let .int64(did) = row["dialogId"],
                  case let .text(fid) = row["filterId"] else { return nil }
            return AyuRegexFilterExclusionRecord(dialogId: did, filterId: fid)
        }
    }

    public func toggleFilterExclusion(dialogId: Int64, filterId: String) {
        guard let db = self.db else { return }
        let count = db.scalarInt64(
            "SELECT COUNT(*) FROM RegexFilterExclusion WHERE dialogId = ? AND filterId = ?;",
            bindings: [.int64(dialogId), .text(filterId)]
        ) ?? 0
        if count > 0 {
            _ = db.execute("DELETE FROM RegexFilterExclusion WHERE dialogId = ? AND filterId = ?;", bindings: [.int64(dialogId), .text(filterId)])
        } else {
            _ = db.execute("INSERT OR IGNORE INTO RegexFilterExclusion (dialogId, filterId) VALUES (?, ?);", bindings: [.int64(dialogId), .text(filterId)])
        }
        self.eventsPipe.putNext(Void())
    }

    // MARK: - Spy Read Marks & Local Online

    public func recordSpyReadMark(userId: Int64, dialogId: Int64, messageId: Int32, readDate: Int32) {
        guard let db = self.db else { return }
        _ = db.execute("""
            INSERT INTO SpyMessageRead (userId, dialogId, messageId, readDate)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(userId, dialogId, messageId) DO UPDATE SET readDate = MIN(SpyMessageRead.readDate, excluded.readDate);
        """, bindings: [.int64(userId), .int64(dialogId), .int64(Int64(messageId)), .int64(Int64(readDate))])
    }

    public func spyReadDate(userId: Int64, dialogId: Int64, messageId: Int32) -> Int32? {
        guard let db = self.db else { return nil }
        if let v = db.scalarInt64(
            "SELECT readDate FROM SpyMessageRead WHERE userId = ? AND dialogId = ? AND messageId >= ? ORDER BY messageId ASC LIMIT 1;",
            bindings: [.int64(userId), .int64(dialogId), .int64(Int64(messageId))]
        ) {
            return Int32(clamping: v)
        }
        return nil
    }

    public func recordSpyLocalOnline(peerId: Int64, date: Int32) {
        guard let db = self.db else { return }
        _ = db.execute("""
            INSERT INTO SpyLocalOnline (peerId, lastSeenDate) VALUES (?, ?)
            ON CONFLICT(peerId) DO UPDATE SET lastSeenDate = MAX(SpyLocalOnline.lastSeenDate, excluded.lastSeenDate);
        """, bindings: [.int64(peerId), .int64(Int64(date))])
    }

    public func spyLocalOnlineDate(peerId: Int64) -> Int32? {
        guard let db = self.db else { return nil }
        return db.scalarInt64("SELECT lastSeenDate FROM SpyLocalOnline WHERE peerId = ?;", bindings: [.int64(peerId)]).map { Int32(clamping: $0) }
    }

    // MARK: - Maintenance & Export / Import

    public func databaseFileSizeBytes() -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: Self.databaseFilePath)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    public func clearAllMessages() {
        guard let db = self.db else { return }
        _ = db.execute("DELETE FROM DeletedMessage;")
        _ = db.execute("DELETE FROM EditedMessage;")
        _ = db.execute("DELETE FROM SpyMessageRead;")
        _ = db.execute("DELETE FROM SpyLocalOnline;")
        _ = db.execute("VACUUM;")
        self.lock.lock()
        self.deletedMessageIdCache.removeAll()
        self.lock.unlock()
        self.invalidateHistory()
        self.eventsPipe.putNext(Void())
    }

    public func exportBundleData() -> Data? {
        guard let db = self.db else { return nil }
        let deleted = db.query("SELECT * FROM DeletedMessage;").compactMap(Self.parseDeletedMessage)
        let edited = db.query("SELECT * FROM EditedMessage;").compactMap(Self.parseEditedMessage)
        let filters = self.allFilters()
        let exclusions = self.allFilterExclusions()
        let bundle = AyuDatabaseExportBundle(
            deletedMessages: deleted,
            editedMessages: edited,
            regexFilters: filters,
            filterExclusions: exclusions
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        return try? encoder.encode(bundle)
    }

    @discardableResult
    public func importBundleData(_ data: Data, replaceExisting: Bool) -> Int {
        guard let bundle = try? JSONDecoder().decode(AyuDatabaseExportBundle.self, from: data) else {
            return 0
        }
        if replaceExisting {
            self.clearAllMessages()
            self.deleteAllFilters()
        }
        for msg in bundle.deletedMessages {
            self.addDeletedMessage(msg)
        }
        for edit in bundle.editedMessages {
            self.addEditedMessage(edit)
        }
        for filter in bundle.regexFilters {
            self.upsertFilter(filter)
        }
        for ex in bundle.filterExclusions {
            _ = self.db?.execute(
                "INSERT OR IGNORE INTO RegexFilterExclusion (dialogId, filterId) VALUES (?, ?);",
                bindings: [.int64(ex.dialogId), .text(ex.filterId)]
            )
        }
        self.eventsPipe.putNext(Void())
        return bundle.deletedMessages.count + bundle.editedMessages.count
    }

    // MARK: - Row Parsers

    private static func int64(_ row: [String: AyuSqliteValue], _ key: String) -> Int64 {
        if case let .int64(v) = row[key] { return v }
        return 0
    }

    private static func text(_ row: [String: AyuSqliteValue], _ key: String) -> String {
        if case let .text(v) = row[key] { return v }
        return ""
    }

    private static func parseDeletedMessage(_ row: [String: AyuSqliteValue]) -> AyuDeletedMessageRecord? {
        return AyuDeletedMessageRecord(
            fakeId: self.int64(row, "fakeId"),
            userId: self.int64(row, "userId"),
            dialogId: self.int64(row, "dialogId"),
            peerId: self.int64(row, "peerId"),
            fromId: self.int64(row, "fromId"),
            authorName: self.text(row, "authorName"),
            topicId: self.int64(row, "topicId"),
            messageId: Int32(clamping: self.int64(row, "messageId")),
            groupedId: self.int64(row, "groupedId"),
            date: Int32(clamping: self.int64(row, "date")),
            editDate: Int32(clamping: self.int64(row, "editDate")),
            views: Int32(clamping: self.int64(row, "views")),
            isIncoming: self.int64(row, "isIncoming") != 0,
            text: self.text(row, "text"),
            entitiesJson: self.text(row, "entitiesJson"),
            mediaType: self.text(row, "mediaType"),
            mediaSummary: self.text(row, "mediaSummary"),
            localMediaPath: self.text(row, "localMediaPath"),
            localThumbPath: self.text(row, "localThumbPath"),
            forwardAuthor: self.text(row, "forwardAuthor"),
            replyToMessageId: Int32(clamping: self.int64(row, "replyToMessageId")),
            entityCreateDate: Int32(clamping: self.int64(row, "entityCreateDate"))
        )
    }

    private static func parseEditedMessage(_ row: [String: AyuSqliteValue]) -> AyuEditedMessageRecord? {
        return AyuEditedMessageRecord(
            fakeId: self.int64(row, "fakeId"),
            userId: self.int64(row, "userId"),
            dialogId: self.int64(row, "dialogId"),
            messageId: Int32(clamping: self.int64(row, "messageId")),
            fromId: self.int64(row, "fromId"),
            authorName: self.text(row, "authorName"),
            date: Int32(clamping: self.int64(row, "date")),
            editDate: Int32(clamping: self.int64(row, "editDate")),
            text: self.text(row, "text"),
            entitiesJson: self.text(row, "entitiesJson"),
            mediaSummary: self.text(row, "mediaSummary"),
            entityCreateDate: Int32(clamping: self.int64(row, "entityCreateDate"))
        )
    }

    private static func parseFilter(_ row: [String: AyuSqliteValue]) -> AyuRegexFilterRecord? {
        let id = self.text(row, "id")
        guard !id.isEmpty else { return nil }
        var dialogId: Int64?
        if case let .int64(did) = row["dialogId"] {
            dialogId = did
        }
        return AyuRegexFilterRecord(
            id: id,
            text: self.text(row, "text"),
            enabled: self.int64(row, "enabled") != 0,
            reversed: self.int64(row, "reversed") != 0,
            caseInsensitive: self.int64(row, "caseInsensitive") != 0,
            dialogId: dialogId
        )
    }
}
