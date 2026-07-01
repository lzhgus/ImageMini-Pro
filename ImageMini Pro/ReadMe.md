# ImageMini Pro

A native macOS image optimization application built with SwiftUI, inspired by ImageOptim. ImageMini Pro provides an intuitive interface for optimizing photos and videos with customizable settings and real-time statistics.

## Overview

ImageMini Pro is a macOS image optimization application that allows users to reduce file sizes while maintaining visual quality. The app features a modern SwiftUI interface with a sidebar navigation system, drag-and-drop functionality, and comprehensive configuration options.

## Features

### Core Functionality
- **Image Optimization**: Reduce file sizes while preserving quality
- **Video Optimization**: Support for MP4 and MOV video files
- **HEIC Support**: Native support for HEIC image files
- **Batch Processing**: Process multiple files simultaneously
- **Drag & Drop**: Intuitive file upload via drag-and-drop or browse dialog

### Operating Modes
- **Optimize Originals**: Modify original files with optional warning dialog
- **Export to Folder**: Save optimized files to a specified directory

### User Interface
- **Sidebar Navigation**: Clean, icon-based navigation with four main sections
- **Drop Zone**: Central area for file uploads with visual feedback
- **Statistics View**: Real-time optimization statistics with circular progress indicator
- **Configuration Panel**: Comprehensive settings for optimization parameters
- **Thumbnail Preview**: Horizontal scrolling view of uploaded images

## Architecture

### Project Structure
```
ImageMini Pro/
├── ImageMini_ProApp.swift          # Main app entry point
├── ContentView.swift               # Root view container
├── Item.swift                      # SwiftData model for persistence
├── Models/
│   └── Configuration.swift         # Configuration model with ObservableObject
├── Views/
│   ├── MainView.swift             # Primary interface with sidebar and content
│   └── ConfigurationView.swift    # Settings and configuration UI
└── Assets.xcassets/               # App icons and visual assets
```

### Key Components

#### MainView (Views/MainView.swift:1)
The primary interface component featuring:
- Sidebar navigation with four sections: Drop Zone, Statistics, Configuration, Settings
- Dynamic content area that updates based on sidebar selection
- File upload handling via NSOpenPanel integration
- Thumbnail display system with animated transitions

#### Configuration Model (Models/Configuration.swift:1)
ObservableObject managing app settings:
- Operation modes (optimize originals vs. export to folder)
- File type optimization preferences
- Resize options for images and videos
- Export path configuration

#### ConfigurationView (Views/ConfigurationView.swift:1)
Comprehensive settings interface featuring:
- Radio button selection for operation modes
- Toggle controls for additional options
- File picker integration for export path selection
- Custom UI components (SmallToggleStyle, RadioButton, ConfigurationSection)

## Technical Implementation

### Frameworks Used
- **SwiftUI**: Modern declarative UI framework
- **SwiftData**: Data persistence and model management
- **AppKit**: macOS-specific functionality (NSOpenPanel, NSApplication)
- **UniformTypeIdentifiers**: File type handling

### Key Features

#### Window Management
- Custom window button hiding (zoom button disabled)
- Fixed minimum window size (800x650)
- Dark theme with consistent color scheme

#### File Handling
- Support for image content types via NSOpenPanel
- Animated file upload with staggered timing
- Thumbnail generation and display system

#### State Management
- @StateObject and @ObservedObject for reactive UI updates
- Published properties for configuration changes
- Binding-based data flow between views

### Custom UI Components

#### CircularProgressView (Views/MainView.swift:151)
Animated progress indicator showing:
- Partial circle with customizable progress (0-62.5% of circle)
- Savings display in MB
- Styled with white foreground and gray background

#### ThumbnailScrollView (Views/MainView.swift:128)
Horizontal scrolling thumbnail display:
- 80x80 pixel thumbnails with rounded corners
- Smooth scale and opacity transitions
- Responsive layout with proper spacing

#### SmallToggleStyle (Views/ConfigurationView.swift:129)
Custom toggle switch implementation:
- Compact 35x22 pixel size
- Blue/gray color scheme
- Smooth sliding animation

## Usage

### Basic Operation
1. Launch ImageMini Pro
2. Select desired operation mode in Configuration panel
3. Drag files to the drop zone or use Browse button
4. Monitor progress in Statistics view
5. Optimized files are processed according to selected mode

### Configuration Options
- **Optimize Originals**: Replaces original files (with optional warning)
- **Export to Folder**: Saves optimized copies to specified directory
- **File Types**: Enable/disable video and HEIC file optimization
- **Resize Options**: Configure image and video resizing parameters

## Development Notes

### Build Requirements
- macOS development environment
- Xcode with SwiftUI support
- Swift 5.9+ compatibility

### Testing Structure
- Unit tests: ImageMini_ProTests.swift
- UI tests: ImageMini_ProUITests.swift and ImageMini_ProUITestsLaunchTests.swift

### Future Enhancements
- Implementation of actual image optimization algorithms
- Progress tracking for batch operations
- Advanced resize options and custom size presets
- Settings persistence and user preferences

## Tech Specs

### Current Implementation Status
The application currently implements the complete UI/UX layer with:
- Fully functional navigation and layout system
- Configuration management and state handling
- File selection and thumbnail preview
- Statistics display framework

### Next Development Phase
Core optimization functionality implementation including:
- Image processing algorithms
- Video optimization capabilities
- Progress tracking and statistics calculation
- File I/O operations for optimization workflows

