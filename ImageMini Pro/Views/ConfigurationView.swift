import SwiftUI
import UniformTypeIdentifiers

struct ConfigurationView: View {
    @ObservedObject var configuration: Configuration
    @State private var isShowingFolderPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Configuration")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            Text("Select how you want ImageMini Pro to operate:")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 16) {
                ConfigurationSection(isSelected: configuration.operationMode == .optimizeOriginals) {
                    VStack(alignment: .leading, spacing: 16) {
                        RadioButton(
                            id: Configuration.OperationMode.optimizeOriginals,
                            label: "Optimize originals",
                            isSelected: configuration.operationMode == .optimizeOriginals,
                            action: { configuration.operationMode = .optimizeOriginals }
                        )
                        
                        HStack {
                            Spacer()
                                .frame(width: 24)
                            Toggle("", isOn: $configuration.warnBeforeReplacing)
                                .toggleStyle(SmallToggleStyle())
                            Text("Warn me before replacing files")
                        }
                        .disabled(configuration.operationMode != .optimizeOriginals)
                        .opacity(configuration.operationMode == .optimizeOriginals ? 1 : 0.5)
                    }
                }
                
                ConfigurationSection(isSelected: configuration.operationMode == .exportToFolder) {
                    VStack(alignment: .leading, spacing: 16) {
                        RadioButton(
                            id: Configuration.OperationMode.exportToFolder,
                            label: "Export to folder",
                            isSelected: configuration.operationMode == .exportToFolder,
                            action: { configuration.operationMode = .exportToFolder }
                        )
                        
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Export to:")
                                TextField("Export path", text: $configuration.exportPath)
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                Button("Change") {
                                    isShowingFolderPicker = true
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            
                            HStack {
                                Text("Resize Images:")
                                Picker("Resize Images", selection: $configuration.resizeImages) {
                                    Text("Original Size").tag("Original Size")
                                    // Add more size options here
                                }
                                .pickerStyle(MenuPickerStyle())
                                
                                Button(action: {
                                    // Implement add size logic
                                }) {
                                    Image(systemName: "plus")
                                    Text("Add size")
                                }
                            }
                            
                            HStack {
                                Text("Resize videos:")
                                Picker("Resize Videos", selection: $configuration.resizeVideos) {
                                    Text("Original Size").tag("Original Size")
                                    // Add more size options here
                                }
                                .pickerStyle(MenuPickerStyle())
                            }
                        }
                        .disabled(configuration.operationMode != .exportToFolder)
                        .opacity(configuration.operationMode == .exportToFolder ? 1 : 0.5)
                    }
                }
            }
            
            Text("Select additional file types to optimize:")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Toggle("", isOn: $configuration.optimizeVideoFiles)
                        .toggleStyle(SmallToggleStyle())
                    Text("Video files (MP4, MOV)")
                }
                
                HStack {
                    Toggle("", isOn: $configuration.optimizeHEICFiles)
                        .toggleStyle(SmallToggleStyle())
                    Text("HEIC image files")
                }
            }
            
            Spacer()
        }
        .fileImporter(
            isPresented: $isShowingFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let selectedURL = urls.first {
                    configuration.exportPath = selectedURL.path
                }
            case .failure(let error):
                print("Error selecting folder: \(error.localizedDescription)")
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.appBackground)
    }
}

struct SmallToggleStyle: ToggleStyle {
    func makeBody(configuration: Self.Configuration) -> some View {
        Button(action: { configuration.isOn.toggle() }) {
            RoundedRectangle(cornerRadius: 16, style: .circular)
                .fill(configuration.isOn ? Color.blue : Color.gray)
                .frame(width: 35, height: 22)
                .overlay(
                    Circle()
                        .fill(Color.white)
                        .shadow(radius: 1)
                        .frame(width: 18, height: 18)
                        .offset(x: configuration.isOn ? 7 : -7)
                )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct ConfigurationSection<Content: View>: View {
    let isSelected: Bool
    let content: Content
    
    init(isSelected: Bool, @ViewBuilder content: () -> Content) {
        self.isSelected = isSelected
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content
        }
        .padding()
        .background(Color.cardSurface)
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
        )
    }
}

struct RadioButton: View {
    let id: Configuration.OperationMode
    let label: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundColor(isSelected ? .blue : .gray)
                Text(label)
                    .foregroundColor(.primary)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}