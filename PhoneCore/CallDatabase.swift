#if !PHONE_ONLY
    import Foundation
    import SQLite3

    struct CallBook: Codable, Equatable {
        var config = CallConfig()
        var previousData: PhoneData?
        var previousRules: [CallRule]?
        var lastCheck: Date?
        var checkOnOpen = false
        var synced: Date?
        var pending = true
        mutating func replace(_ next: CallConfig) {
            if config.data != next.data { previousData = config.data }
            if config.rules != next.rules { previousRules = config.rules }
            config = next
            pending = true
        }
    }

    // Configuration and rollback generations are stored together. Only the compiled list
    // of effective entries is ever shared with the extension.
    final class CallDatabase {
        private var db: OpaquePointer?
        private let problem = CallIssue("本机电话数据库不可用，未覆盖原数据。请解锁或检查存储空间。")
        init(url: URL) throws {
            guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK
            else {
                sqlite3_close(db)
                db = nil
                throw problem
            }
            try execute(
                "PRAGMA secure_delete=ON; CREATE TABLE IF NOT EXISTS phone_book(id INTEGER PRIMARY KEY, value BLOB NOT NULL); CREATE TABLE IF NOT EXISTS directory(number INTEGER PRIMARY KEY, action TEXT NOT NULL, label TEXT NOT NULL);"
            )
        }
        deinit { sqlite3_close(db) }
        private func execute(_ sql: String) throws {
            guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw problem }
        }
        func load() throws -> CallBook? {
            var stmt: OpaquePointer?
            guard
                sqlite3_prepare_v2(db, "SELECT value FROM phone_book WHERE id=1", -1, &stmt, nil) == SQLITE_OK
            else { throw problem }
            defer { sqlite3_finalize(stmt) }
            let result = sqlite3_step(stmt)
            if result == SQLITE_DONE { return nil }
            guard result == SQLITE_ROW, let ptr = sqlite3_column_blob(stmt, 0) else { throw problem }
            let data = Data(bytes: ptr, count: Int(sqlite3_column_bytes(stmt, 0)))
            return try JSONDecoder().decode(CallBook.self, from: data)
        }
        func save(_ book: CallBook, index: [CallEntry]? = nil) throws {
            let data = try JSONEncoder().encode(book)
            try execute("BEGIN IMMEDIATE")
            do {
                try put(data)
                if let index { try rebuild(index) }
                try execute("COMMIT")
            } catch {
                try? execute("ROLLBACK")
                throw error
            }
        }
        private func put(_ data: Data) throws {
            var stmt: OpaquePointer?
            guard
                sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO phone_book VALUES(1,?)", -1, &stmt, nil)
                    == SQLITE_OK
            else { throw problem }
            defer { sqlite3_finalize(stmt) }
            try data.withUnsafeBytes { bytes in
                guard sqlite3_bind_blob(stmt, 1, bytes.baseAddress, Int32(bytes.count), nil) == SQLITE_OK,
                    sqlite3_step(stmt) == SQLITE_DONE
                else { throw problem }
            }
        }
        private func rebuild(_ entries: [CallEntry]) throws {
            try execute("DELETE FROM directory")
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "INSERT INTO directory VALUES(?,?,?)", -1, &stmt, nil) == SQLITE_OK
            else { throw problem }
            defer { sqlite3_finalize(stmt) }
            let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            for entry in entries {
                sqlite3_reset(stmt)
                guard sqlite3_bind_int64(stmt, 1, entry.id) == SQLITE_OK,
                    sqlite3_bind_text(stmt, 2, entry.action.rawValue, -1, copy) == SQLITE_OK,
                    sqlite3_bind_text(stmt, 3, entry.label, -1, copy) == SQLITE_OK,
                    sqlite3_step(stmt) == SQLITE_DONE
                else { throw problem }
            }
        }
    }
#endif
