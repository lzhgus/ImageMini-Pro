import Foundation

public class Configuration: ObservableObject {
    @Published public var operationMode: OperationMode = .exportToFolder
    @Published public var warnBeforeReplacing: Bool = true
    @Published public var exportPath: String = ""
    @Published public var resizeImages: String = "Original Size"
    @Published public var resizeVideos: String = "Original Size"
    @Published public var optimizeVideoFiles: Bool = true
    @Published public var optimizeHEICFiles: Bool = true
    
    public enum OperationMode: Hashable {
        case optimizeOriginals
        case exportToFolder
    }
    
    /// Sync from persisted UserPreferences on init
    public init() {
        let prefs = UserPreferences.shared
        self.operationMode = prefs.operationMode
        self.exportPath = prefs.exportPath
    }
}
