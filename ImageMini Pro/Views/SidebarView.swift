import SwiftUI

// MARK: - SidebarTab

enum SidebarTab: Int, CaseIterable {
    case files = 0
    case statistics = 1
    case optimizationSettings = 2

    var icon: String {
        switch self {
        case .files: return "doc.on.doc"
        case .statistics: return "chart.bar"
        case .optimizationSettings: return "gearshape"
        }
    }

    var tooltip: String {
        switch self {
        case .files: return "Files"
        case .statistics: return "Statistics"
        case .optimizationSettings: return "Settings"
        }
    }

    /// Tabs shown in the sidebar.
    static var topTabs: [SidebarTab] {
        [.files, .statistics, .optimizationSettings]
    }
}

// MARK: - SidebarView

struct SidebarView: View {
    @Binding var selectedTab: SidebarTab

    @State private var hoveredTab: SidebarTab?

    var body: some View {
        VStack(spacing: 0) {
            tabButtons
            Spacer()
        }
        .frame(width: 60)
        .background(.ultraThinMaterial)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.subtleBorder)
                .frame(width: 0.5)
        }
    }

    // MARK: - Tab Buttons

    private var tabButtons: some View {
        VStack(spacing: 4) {
            ForEach(SidebarTab.topTabs, id: \.rawValue) { tab in
                tabButton(for: tab)
            }
        }
        .padding(.top, 12)
    }

    private func tabButton(for tab: SidebarTab) -> some View {
        let isSelected = selectedTab == tab
        let isHovered = hoveredTab == tab

        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                selectedTab = tab
            }
        } label: {
            Image(systemName: tab.icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isSelected ? Color.accentColor : (isHovered ? Color.primary : Color.secondary))
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(isSelected ? 0.12 : (isHovered ? 0.06 : 0)))
                )
                .animation(.easeInOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredTab = hovering ? tab : nil
        }
        .help(tab.tooltip)
    }

}
