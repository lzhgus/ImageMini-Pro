import Foundation
import SwiftUI

/// A single optimization session record.
struct SessionRecord: Codable, Identifiable {
    let id: UUID
    let date: Date
    let imageCount: Int
    let optimizedCount: Int
    let failedCount: Int
    let skippedCount: Int
    let totalOriginalBytes: Int64
    let totalSavedBytes: Int64
    let runtimeSeconds: TimeInterval

    var savingsPercent: Double {
        guard totalOriginalBytes > 0 else { return 0 }
        return Double(totalSavedBytes) / Double(totalOriginalBytes) * 100
    }

    var reducedText: String {
        ByteCountFormatter.string(fromByteCount: totalSavedBytes, countStyle: .file)
    }

    var savingsText: String {
        String(format: "%.1f%%", savingsPercent)
    }

    var runtimeText: String {
        if runtimeSeconds < 1 { return "<1s" }
        if runtimeSeconds < 60 { return "\(Int(runtimeSeconds))s" }
        let minutes = Int(runtimeSeconds) / 60
        let seconds = Int(runtimeSeconds) % 60
        return "\(minutes)m \(seconds)s"
    }

    var dateText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d/yy h:mm a"
        return formatter.string(from: date)
    }
}

/// Persistent all-time statistics backed by UserDefaults.
class StatisticsTracker: ObservableObject {
    static let shared = StatisticsTracker()

    private let defaults = UserDefaults.standard
    private let sessionsKey = "allTimeSessionRecords"

    @Published var totalBytesSaved: Int64 {
        didSet { defaults.set(totalBytesSaved, forKey: "allTimeTotalBytesSaved") }
    }

    @Published var totalFilesProcessed: Int {
        didSet { defaults.set(totalFilesProcessed, forKey: "allTimeTotalFilesProcessed") }
    }

    @Published var totalFilesOptimized: Int {
        didSet { defaults.set(totalFilesOptimized, forKey: "allTimeTotalFilesOptimized") }
    }

    @Published var startDateTimestamp: Double {
        didSet { defaults.set(startDateTimestamp, forKey: "allTimeStartDate") }
    }

    @Published var sessions: [SessionRecord] = []

    private init() {
        let d = UserDefaults.standard
        self.totalBytesSaved = Int64(d.integer(forKey: "allTimeTotalBytesSaved"))
        self.totalFilesProcessed = d.integer(forKey: "allTimeTotalFilesProcessed")
        self.totalFilesOptimized = d.integer(forKey: "allTimeTotalFilesOptimized")
        let stored = d.double(forKey: "allTimeStartDate")
        self.startDateTimestamp = stored > 0 ? stored : Date().timeIntervalSince1970
        self.sessions = loadSessions()
    }

    var startDate: Date {
        Date(timeIntervalSince1970: startDateTimestamp)
    }

    var totalBytesSavedText: String {
        ByteCountFormatter.string(fromByteCount: totalBytesSaved, countStyle: .file)
    }

    var startDateText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        return formatter.string(from: startDate)
    }

    /// Record a completed optimization job (updates aggregate counters).
    func recordCompletion(savedBytes: Int64, wasOptimized: Bool) {
        totalFilesProcessed += 1
        if wasOptimized && savedBytes > 0 {
            totalFilesOptimized += 1
            totalBytesSaved += savedBytes
        }
    }

    /// Record a full session when batch processing finishes.
    func recordSession(
        imageCount: Int,
        optimizedCount: Int,
        failedCount: Int,
        skippedCount: Int,
        totalOriginalBytes: Int64,
        totalSavedBytes: Int64,
        runtimeSeconds: TimeInterval
    ) {
        let record = SessionRecord(
            id: UUID(),
            date: Date(),
            imageCount: imageCount,
            optimizedCount: optimizedCount,
            failedCount: failedCount,
            skippedCount: skippedCount,
            totalOriginalBytes: totalOriginalBytes,
            totalSavedBytes: totalSavedBytes,
            runtimeSeconds: runtimeSeconds
        )
        sessions.insert(record, at: 0) // newest first
        saveSessions()
    }

    /// Export session log as CSV string.
    func exportSessionsCSV() -> String {
        var csv = "Date,Images,Optimized,Failed,Skipped,Reduced,Savings,Runtime\n"
        for s in sessions {
            csv += "\"\(s.dateText)\",\(s.imageCount),\(s.optimizedCount),\(s.failedCount),\(s.skippedCount),\(s.reducedText),\(s.savingsText),\(s.runtimeText)\n"
        }
        return csv
    }

    /// Reset all statistics.
    func reset() {
        totalBytesSaved = 0
        totalFilesProcessed = 0
        totalFilesOptimized = 0
        startDateTimestamp = Date().timeIntervalSince1970
        sessions.removeAll()
        saveSessions()
    }

    // MARK: - Persistence

    private func loadSessions() -> [SessionRecord] {
        guard let data = defaults.data(forKey: sessionsKey) else { return [] }
        return (try? JSONDecoder().decode([SessionRecord].self, from: data)) ?? []
    }

    private func saveSessions() {
        if let data = try? JSONEncoder().encode(sessions) {
            defaults.set(data, forKey: sessionsKey)
        }
    }
}
