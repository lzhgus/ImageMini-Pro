import Foundation
import CryptoKit
import SQLite3

/// SQLite-backed results cache. Stores optimization results keyed by
/// SHA256(file content + settings hash). Skips already-optimized files.
actor ResultsCache {
    static let shared = ResultsCache()

    private var db: OpaquePointer?
    private let dbPath: String

    private var isSetUp = false

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ImageMini Pro", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        dbPath = dir.appendingPathComponent("results_cache.sqlite").path
    }

    // MARK: - Database

    private func ensureOpen() {
        guard !isSetUp else { return }
        isSetUp = true
        guard sqlite3_open(dbPath, &db) == SQLITE_OK else {
            print("Failed to open results cache database")
            return
        }
        // WAL mode for concurrent reads
        sqlite3_exec(db, "PRAGMA journal_mode=WAL;", nil, nil, nil)
        let sql = """
        CREATE TABLE IF NOT EXISTS cache (
            hash TEXT PRIMARY KEY,
            original_size INTEGER NOT NULL,
            optimized_size INTEGER NOT NULL,
            best_tool TEXT NOT NULL,
            created_at REAL NOT NULL
        );
        """
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    // MARK: - Public API

    struct CachedResult {
        let originalSize: Int64
        let optimizedSize: Int64
        let bestTool: String
    }

    /// Look up a cached result for a file with the current settings.
    func lookup(fileURL: URL, settingsHash: Int) -> CachedResult? {
        ensureOpen()
        guard let hash = computeHash(fileURL: fileURL, settingsHash: settingsHash) else { return nil }

        let sql = "SELECT original_size, optimized_size, best_tool FROM cache WHERE hash = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, hash, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))

        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }

        return CachedResult(
            originalSize: sqlite3_column_int64(stmt, 0),
            optimizedSize: sqlite3_column_int64(stmt, 1),
            bestTool: String(cString: sqlite3_column_text(stmt, 2))
        )
    }

    /// Store a result in the cache.
    func store(fileURL: URL, settingsHash: Int, originalSize: Int64, optimizedSize: Int64, bestTool: String) {
        ensureOpen()
        guard let hash = computeHash(fileURL: fileURL, settingsHash: settingsHash) else { return }

        let sql = "INSERT OR REPLACE INTO cache (hash, original_size, optimized_size, best_tool, created_at) VALUES (?, ?, ?, ?, ?);"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, hash, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        sqlite3_bind_int64(stmt, 2, originalSize)
        sqlite3_bind_int64(stmt, 3, optimizedSize)
        sqlite3_bind_text(stmt, 4, bestTool, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        sqlite3_bind_double(stmt, 5, Date().timeIntervalSince1970)

        sqlite3_step(stmt)
    }

    /// Clear all cached results.
    func clearAll() {
        sqlite3_exec(db, "DELETE FROM cache;", nil, nil, nil)
    }

    // MARK: - Hashing

    /// Compute SHA256 of (file content prefix + file size + settings hash).
    /// Uses only the first 64KB of the file for speed on large files.
    private func computeHash(fileURL: URL, settingsHash: Int) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { handle.closeFile() }

        let prefix = handle.readData(ofLength: 65536)
        let fileSize = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

        var hasher = SHA256()
        hasher.update(data: prefix)
        withUnsafeBytes(of: fileSize) { hasher.update(bufferPointer: $0) }
        withUnsafeBytes(of: settingsHash) { hasher.update(bufferPointer: $0) }

        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    deinit {
        sqlite3_close(db)
    }
}
