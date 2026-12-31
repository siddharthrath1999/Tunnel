// The library's database: SQLite, through a deliberately small wrapper
// (from prototype 6).
import Foundation
import SQLite3

struct StoreError: Error, CustomStringConvertible {
    let description: String
    var code: Int32 = 0
}

final class Store {
    private var db: OpaquePointer?
    private let path: String
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    /// SQLITE_IOERR_VNODE: Apple's SQLite says the file changed under it, which
    /// backup tools cause (Google Drive's uploader did, in testing).
    private static let fileChangedUnderneath: Int32 = 6922
    /// How often the database had to be reopened after that.
    private(set) var reopenCount = 0

    init(path: String) throws {
        self.path = path
        try open()
    }

    deinit { close() }

    /// Lets go of the file, before it's moved: nothing may be asked of this afterwards.
    func close() {
        sqlite3_close(db)
        db = nil
    }

    private func open() throws {
        guard sqlite3_open(path, &db) == SQLITE_OK else {
            throw StoreError(description: "can't open \(path)", code: sqlite3_extended_errcode(db))
        }
        sqlite3_busy_timeout(db, 4000) // (a film opened from Finder reads the library too: wait for each other)
        // NORMAL with WAL: safe from corruption, and a write no longer waits for the disk to confirm it.
        try exec("PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA foreign_keys = ON;")
    }

    /// Runs `body`; if the file changed underneath, reopens it and tries again,
    /// a few times, as a backup tool may touch it more than once.
    private func retrying<T>(_ body: () throws -> T) throws -> T {
        for attempt in 1... {
            do {
                return try body()
            } catch let error as StoreError where error.code == Store.fileChangedUnderneath && attempt < 5 {
                sqlite3_close(db)
                db = nil
                Thread.sleep(forTimeInterval: 0.05 * Double(attempt))
                try open()
                reopenCount += 1
            }
        }
        fatalError("unreachable")
    }

    /// Whether that's SQLite saying the file itself is damaged, or no library at all.
    static func isDamage(_ error: any Error) -> Bool { [SQLITE_CORRUPT, SQLITE_NOTADB].contains(((error as? StoreError)?.code ?? 0) & 0xff) }

    /// Reads through the whole file to see that everything in it holds together.
    func isWhole() throws -> Bool { try rows("PRAGMA quick_check(1)").first?.first as? String == "ok" }

    func exec(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw error() }
    }

    /// Runs one statement; returns the new row's id for an insert.
    @discardableResult
    func run(_ sql: String, _ values: Any?...) throws -> Int64 {
        try retrying {
            let statement = try prepare(sql, values)
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_DONE else { throw error() }
            return sqlite3_last_insert_rowid(db)
        }
    }

    func rows(_ sql: String, _ values: Any?...) throws -> [[Any?]] {
        try retrying {
            let statement = try prepare(sql, values)
            defer { sqlite3_finalize(statement) }
            var result: [[Any?]] = []
            while true {
                let rc = sqlite3_step(statement)
                if rc == SQLITE_DONE { break }
                guard rc == SQLITE_ROW else { throw error() }
                result.append((0..<sqlite3_column_count(statement)).map { column(statement, $0) })
            }
            return result
        }
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try exec("BEGIN")
        do {
            let value = try body()
            try exec("COMMIT")
            return value
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    private func prepare(_ sql: String, _ values: [Any?]) throws -> OpaquePointer? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw error() }
        for (offset, value) in values.enumerated() {
            let i = Int32(offset + 1)
            switch value {
            case nil: sqlite3_bind_null(statement, i)
            case let v as Int: sqlite3_bind_int64(statement, i, Int64(v))
            case let v as Int64: sqlite3_bind_int64(statement, i, v)
            case let v as Bool: sqlite3_bind_int64(statement, i, v ? 1 : 0)
            case let v as Double: sqlite3_bind_double(statement, i, v)
            case let v as String: sqlite3_bind_text(statement, i, v, -1, Store.transient)
            case let v as Data:
                _ = v.withUnsafeBytes { sqlite3_bind_blob(statement, i, $0.baseAddress, Int32(v.count), Store.transient) }
            default:
                sqlite3_finalize(statement)
                throw StoreError(description: "can't store \(type(of: value!))")
            }
        }
        return statement
    }

    private func column(_ statement: OpaquePointer?, _ i: Int32) -> Any? {
        switch sqlite3_column_type(statement, i) {
        case SQLITE_INTEGER: return sqlite3_column_int64(statement, i)
        case SQLITE_FLOAT: return sqlite3_column_double(statement, i)
        case SQLITE_TEXT: return String(cString: sqlite3_column_text(statement, i))
        case SQLITE_BLOB:
            let count = Int(sqlite3_column_bytes(statement, i))
            guard count > 0, let bytes = sqlite3_column_blob(statement, i) else { return Data() }
            return Data(bytes: bytes, count: count)
        default: return nil
        }
    }

    private func error() -> StoreError {
        StoreError(description: "\(String(cString: sqlite3_errmsg(db))) (SQLite \(sqlite3_extended_errcode(db)), errno \(sqlite3_system_errno(db)))",
                   code: sqlite3_extended_errcode(db))
    }
}
