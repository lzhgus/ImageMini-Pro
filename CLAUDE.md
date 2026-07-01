# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Development Commands

### Building and Running
- **Build**: Use Xcode's build system (`Cmd+B`) or `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build`
- **Run**: Launch from Xcode (`Cmd+R`) or build and run the generated `.app` bundle
- **Clean**: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" clean`

### Testing
- **Run Unit Tests**: `xcodebuild test -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" -destination 'platform=macOS'`
- **Run UI Tests**: Tests are located in `ImageMini ProUITests/` directory
- **Single Test Class**: Use Xcode's test navigator or `xcodebuild test -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" -only-testing:ImageMini_ProTests/TestClassName`

## Important Build Configuration

### Code Signing for Bundled Tools
The app includes bundled optimization tools (jpegoptim, jpegtran, oxipng, pngquant) that must be properly signed to work under macOS Hardened Runtime.

**To add the signing build phase in Xcode:**
1. Select the "ImageMini Pro" target
2. Go to "Build Phases" tab
3. Click "+" → "New Run Script Phase"
4. Name it "Sign Bundled Tools"
5. Set the script to: `"${SRCROOT}/scripts/sign_bundled_tools.sh"`
6. Drag this phase to run AFTER "Copy Bundle Resources"

This ensures bundled tools are properly signed with your developer identity and will work in production builds.

## Architecture Overview

### Core Architecture Pattern
ImageMini Pro follows a **SwiftUI + ObservableObject** reactive architecture with these key components:

1. **State Management Flow**:
   - `Configuration` model (ObservableObject) → `MainView` (@StateObject) → `ConfigurationView` (@ObservedObject)
   - Local UI state managed with `@State` in individual views
   - Two-way data binding using `$configuration.property` syntax

2. **Navigation Architecture**:
   - Sidebar-based navigation using enum `SidebarItem` (.dropZone, .statistics, .configuration, .settings)
   - Content area switches views based on `selectedSidebarItem` state
   - Navigation state drives conditional view rendering in `MainView.content`

3. **View Hierarchy Pattern**:
   ```
   ImageMini_ProApp → ContentView → MainView
                                  ├── sidebar (navigation)
                                  └── content (conditional views)
   ```

### Key Architectural Components

#### Configuration Management
- **Models/Configuration.swift**: Central configuration store using `@Published` properties
- Supports two operation modes: `.optimizeOriginals` and `.exportToFolder`
- Reactive updates automatically propagate to all observing views

#### Custom UI Components
- **SmallToggleStyle**: Custom toggle switch (35x22px, blue/gray theme)
- **ConfigurationSection**: Wrapper component with selection highlighting
- **RadioButton**: Custom radio button with enum-based selection
- **CircularProgressView**: Statistics display with partial circle progress (0-62.5%)
- **ThumbnailScrollView**: Horizontal scrolling image preview (80x80px thumbnails)

#### AppKit Integration Points
- **File Selection**: `NSOpenPanel` integration in `MainView.browseImages()`
- **Image Handling**: Direct `NSImage` usage for image processing
- **Window Management**: Custom window button hiding via `NSApplication.shared.windows`
- **macOS Features**: Sandbox entitlements for file access, HEIC file support

### Data Flow Patterns

#### State Ownership
- `MainView` owns `Configuration` via `@StateObject`
- `ConfigurationView` observes shared `Configuration` via `@ObservedObject`
- Local UI state (file pickers, animations) remains in respective views

#### Event Handling
- Radio buttons use closure-based actions: `action: { configuration.operationMode = .mode }`
- File operations trigger state updates that automatically update UI
- Binding syntax enables two-way data flow for form controls

### Important Implementation Details

#### SwiftData Integration
- App-level `ModelContainer` setup with `Item` model for persistence
- Currently minimal persistence usage (ready for expansion)
- Shared container injected via `.modelContainer(sharedModelContainer)`

#### macOS Sandboxing
- **Entitlements**: Read-only access to user-selected files (`com.apple.security.files.user-selected.read-only`)
- **App Sandbox**: Enabled (`com.apple.security.app-sandbox`)
- File access requires user selection through system dialogs

#### UI Styling Consistency
- **Color Scheme**: Dark theme with `Color(white: 0.1)` background, `Color(white: 0.15)` elevated surfaces
- **Layout**: Minimum window size 800x650, sidebar width 60px
- **Animation**: Smooth transitions using `.easeInOut` with staggered timing for image uploads

## Working with This Codebase

### Adding New Views
- Follow the pattern of creating computed properties for major UI sections
- Use `@ObservedObject` when accessing shared `Configuration`
- Maintain consistent dark theme color values and spacing

### Extending Configuration
- Add new `@Published` properties to `Configuration` class
- Update `ConfigurationView` to include UI controls for new settings
- Consider operation mode dependencies when adding new options

### Custom Components
- Follow existing component patterns (parameterized properties, closure actions)
- Use consistent styling (colors, sizes, animations)
- Support both binding and action-based communication patterns

### File Operations
- Always use `NSOpenPanel` for file selection to maintain sandbox compliance
- Handle `NSImage` creation safely with nil checking
- Consider asynchronous operations for file processing to maintain UI responsiveness

### Testing Considerations
- Unit tests should focus on `Configuration` model behavior
- UI tests should verify navigation and state changes
- Test both operation modes and their associated UI state changes