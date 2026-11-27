import Foundation
import sqlcipher

public enum AyuSqliteValue {
    case null
    case int64(Int64)
    case double(Double)
    case text(String)
    case data(Data)
}

private let ayuSqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class AyuSqliteDatabase: @unchecked Sendable {
    private let lock = NSLock()
    private var database: Database?
    private let path: String

    public init?(path: String) {
        self.path = path
        let directory = (path as NSString).deletingLastPathComponent
        if !directory.isEmpty {
            try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: nil)
        }
        switch Database.open(path, readOnly: false) {
        case let .success(db):
            self.database = db
            _ = db.execute("PRAGMA journal_mode=WAL;")
            _ = db.execute("PRAGMA synchronous=NORMAL;")
            _ = db.execute("PRAGMA foreign_keys=ON;")
        case .failure:
            return nil
        }
    }

    public func setWALEnabled(_ enabled: Bool) {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let db = self.database else { return }
        _ = db.execute(enabled ? "PRAGMA journal_mode=WAL;" : "PRAGMA journal_mode=DELETE;")
    }

    @discardableResult
    public func execute(_ sql: String) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let db = self.database else { return false }
        return db.execute(sql)
    }

    @discardableResult
    public func execute(_ sql: String, bindings: [AyuSqliteValue]) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let db = self.database, let handle = db.handle else { return false }

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            return false
        }
        defer { sqlite3_finalize(stmt) }

        Self.bind(bindings, to: stmt)
        let rc = sqlite3_step(stmt)
        return rc == SQLITE_DONE || rc == SQLITE_ROW
    }

    public func query(_ sql: String, bindings: [AyuSqliteValue] = []) -> [[String: AyuSqliteValue]] {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let db = self.database, let handle = db.handle else { return [] }

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            return []
        }
        defer { sqlite3_finalize(stmt) }

        Self.bind(bindings, to: stmt)

        let columnCount = sqlite3_column_count(stmt)
        var columnNames: [String] = []
        columnNames.reserveCapacity(Int(columnCount))
        for i in 0 ..< columnCount {
            if let cName = sqlite3_column_name(stmt, i) {
                columnNames.append(String(cString: cName))
            } else {
                columnNames.append("col_\(i)")
            }
        }

        var rows: [[String: AyuSqliteValue]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            var row: [String: AyuSqliteValue] = [:]
            for i in 0 ..< columnCount {
                let name = columnNames[Int(i)]
                let colType = sqlite3_column_type(stmt, i)
                switch colType {
                case SQLITE_INTEGER:
                    row[name] = .int64(sqlite3_column_int64(stmt, i))
                case SQLITE_FLOAT:
                    row[name] = .double(sqlite3_column_double(stmt, i))
                case SQLITE_TEXT:
                    if let textPtr = sqlite3_column_text(stmt, i) {
                        row[name] = .text(String(cString: textPtr))
                    } else {
                        row[name] = .text("")
                    }
                case SQLITE_BLOB:
                    let byteCount = Int(sqlite3_column_bytes(stmt, i))
                    if byteCount > 0, let bytes = sqlite3_column_blob(stmt, i) {
                        row[name] = .data(Data(bytes: bytes, count: byteCount))
                    } else {
                        row[name] = .data(Data())
                    }
                default:
                    row[name] = .null
                }
            }
            rows.append(row)
        }
        return rows
    }

    public func scalarInt64(_ sql: String, bindings: [AyuSqliteValue] = []) -> Int64? {
        let rows = self.query(sql, bindings: bindings)
        guard let first = rows.first, let value = first.values.first else {
            return nil
        }
        if case let .int64(v) = value {
            return v
        }
        return nil
    }

    private static func bind(_ values: [AyuSqliteValue], to stmt: OpaquePointer) {
        for (idx, value) in values.enumerated() {
            let paramIndex = Int32(idx + 1)
            switch value {
            case .null:
                sqlite3_bind_null(stmt, paramIndex)
            case let .int64(v):
                sqlite3_bind_int64(stmt, paramIndex, v)
            case let .double(v):
                sqlite3_bind_double(stmt, paramIndex, v)
            case let .text(str):
                let utf8 = Array(str.utf8)
                if utf8.isEmpty {
                    sqlite3_bind_text(stmt, paramIndex, "", 0, ayuSqliteTransient)
                } else {
                    utf8.withUnsafeBufferPointer { buf in
                        let ptr = UnsafeRawPointer(buf.baseAddress!).assumingMemoryBound(to: CChar.self)
                        sqlite3_bind_text(stmt, paramIndex, ptr, Int32(buf.count), ayuSqliteTransient)
                    }
                }
            case let .data(data):
                if data.isEmpty {
                    sqlite3_bind_blob(stmt, paramIndex, nil, 0, ayuSqliteTransient)
                } else {
                    data.withUnsafeBytes { rawBuf in
                        sqlite3_bind_blob(stmt, paramIndex, rawBuf.baseAddress, Int32(rawBuf.count), ayuSqliteTransient)
                    }
                }
            }
        }
    }
}
