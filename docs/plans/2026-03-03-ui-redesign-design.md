# ImageMini Pro UI Redesign

## Overview

Redesign ImageMini Pro from a basic grid-based image optimizer into a visually stunning, JPEGmini-inspired experience with stacked card animations, a circular progress gauge, and Apple Liquid Glass design accents. Remove the before/after comparison feature. Focus on a visual-first workflow with satisfying animations.

## Design Decisions

| Decision | Choice |
|----------|--------|
| Layout | 3-column: sidebar + canvas + stats panel |
| Photo display | Stacked cards with fan-out |
| Stats panel | Circular arc gauge + stats list |
| Sidebar | 3 tabs + bottom gear |
| Visual style | Dark theme + Liquid Glass accents |

---

## 1. Layout Architecture

### 3-Column Layout

```
┌──┬─────────────────────────────┬──────────────┐
│  │                             │  ╭─────╮     │
│📁│                             │  │ 1.8  │     │
│📊│      Main Canvas            │  │ MB   │     │
│⚙️│      (drop zone /           │  ╰─────╯     │
│  │       photo stack)          │  SAVED        │
│  │                             │──────────────│
│  │                             │ Photos  1/1  │
│  │                             │──────────────│
│  │                             │ Savings 62%  │
│  │                             │──────────────│
│⚙️│                             │ All-time     │
│  │                             │ 9.5 MB       │
└──┴─────────────────────────────┴──────────────┘
```

- **Sidebar**: ~60px wide, dark translucent glass material
  - Top: 3 tab icons (Files, Statistics, Optimization Settings)
  - Bottom: Gear icon for app preferences
  - Selected tab has glass highlight pill
  - Tooltip on hover
- **Main Canvas**: Flexible width, deep dark background `Color(white: 0.08)`
  - Full drag-and-drop target across entire area
  - Content changes based on sidebar tab + state
- **Stats Panel**: ~220px wide, glass material with subtle border
  - Always visible on the Files tab
  - Contains circular gauge + stat rows
- **Window**: Minimum 900x650, titlebar hidden, traffic lights in sidebar area

---

## 2. Main Canvas: Drop Zone & Photo Stack

### State 1: Empty (Drop Zone)

- Large bold text: **"DROP IMAGES HERE"** (~48pt, heavy weight, muted gray `Color(white: 0.3)`)
- Below text: "or" label + **"Browse"** button with glass material styling
- Keyboard hint: subtle "⌘O" label
- On drag hover: subtle dashed border appears, text brightens, slight scale pulse

### State 2: Processing

- Photo cards animate in from drop point with spring animation
- Each card has:
  - White border "Polaroid" frame (8px border, rounded corners)
  - Slight random rotation (±3°)
  - Circular progress ring around the card border during processing
  - On completion: ring fills green → green checkmark badge fades in
- Multiple photos stack with offset (each card ~8px translated + slight rotation)
- Most recently processed photo sits on top
- The "DROP IMAGES HERE" text fades to reduced opacity behind the stack

### State 3: Completed (Stacked)

- All processed photos stacked in center as a deck
- Each card slightly offset + rotated to show depth
- Top card is fully visible with savings badge
- **Click stack** → cards fan out into a grid with staggered spring animations
- **Fanned state**: Each card shows thumbnail, filename, savings % (green badge)
- **Click a fanned card** → zooms to hero preview (large centered view)
- **Click stack again or Escape** → cards collapse back to stack with spring animation

### Drop Animation Sequence

1. File dropped → card appears small at drop point with bounce (scale 0.3 → 1.0)
2. Card springs to center of canvas with random rotation
3. Processing ring animates around card border (circular progress)
4. Ring completes → green pulse animation → card settles into stack position
5. Stats panel gauge animates up simultaneously

---

## 3. Stats Panel (Right Side)

### Circular Arc Gauge

- ~180° arc (semi-circle), dark track with green gradient fill
- Large number in center (e.g., "1.80") — animates with counting effect
- "MB SAVED" label below the number
- During processing: gauge arc animates smoothly, number counts up
- "Stop" button appears below gauge during processing

### Stat Rows (below gauge, separated by subtle glass dividers)

1. **Photos**: Bold "1 / 1" (processed / total), subtitle "No resize"
2. **Savings**: Bold "62.0%", subtitle "Total reduction / total original size"
3. **All-time savings**: Bold "9.5 MB", subtitle "Started: Mar 2026"

### Behavior

- All numbers animate when values change (spring counting animation)
- Gauge arc color: gray when idle, green gradient when there are savings
- During processing: gauge shows incremental progress

---

## 4. Sidebar Views

### Files Tab (📁) — Default

Main canvas shows the drop zone / photo stack as described above.
Stats panel is visible on the right.

### Statistics Tab (📊)

Main canvas switches to a statistics dashboard:
- **Top row**: 4 glass cards in a horizontal row
  - Total Savings (with chart icon)
  - Total Photos (with image icon)
  - Total Videos (with film icon)
  - Avg. Reduction (with percent icon)
- **Table below**: Processing history with columns:
  - Date, Images, Reduced, Savings, Runtime
- **Bottom**: "Export Log" link
- Stats panel hides when on this tab (full-width dashboard)

### Optimization Settings Tab (⚙️)

Main canvas shows optimization configuration:
- **Operation Mode**: Radio toggle — "Optimize Originals" / "Export to Folder"
- **Export Path**: Folder picker (visible when Export mode selected)
- **Optimization Level**: Segmented control (Low / Medium / High)
- **File Types**: Toggles for HEIC, WebP support
- All controls use glass material styling
- Stats panel hides on this tab

### Bottom Gear → App Preferences

Opens existing SettingsSheet as a modal with tabs:
- General, Quality, Tools, Advanced

---

## 5. Visual Style: Dark Theme + Liquid Glass

### Color Palette

| Element | Color |
|---------|-------|
| Canvas background | `Color(white: 0.08)` |
| Sidebar background | Glass material (ultra-thin, dark) |
| Stats panel background | Glass material (thin, dark) |
| Card border | White (Polaroid frame) |
| Text primary | `Color(white: 0.9)` |
| Text secondary | `Color(white: 0.45)` |
| Drop zone text | `Color(white: 0.3)` heavy weight |
| Accent / savings | Green gradient |
| Gauge track | `Color(white: 0.15)` |
| Gauge fill | Linear gradient green |

### Glass Materials

Use `.ultraThinMaterial` and `.thinMaterial` for Liquid Glass effect:
- Sidebar: `.ultraThinMaterial` with dark tint
- Stats panel: `.thinMaterial` with subtle border `Color(white: 0.15)`
- Buttons: `.ultraThinMaterial` with rounded rect shape
- Selected sidebar tab: `.regularMaterial` highlight pill
- Fanned card overlays: `.ultraThinMaterial` for info badges

### Typography

- Drop zone headline: `.system(size: 48, weight: .heavy)`
- Gauge number: `.system(size: 42, weight: .bold, design: .rounded)`
- Stat values: `.system(size: 24, weight: .bold)`
- Stat labels: `.system(size: 12, weight: .medium)` secondary color
- Card badges: `.system(size: 11, weight: .semibold, design: .monospaced)`

### Animations

| Animation | Spec |
|-----------|------|
| Card drop entrance | Spring: response 0.5, damping 0.75 |
| Card stack settle | Spring: response 0.3, damping 0.85 |
| Fan out / collapse | Spring: response 0.4, damping 0.8, staggered 0.05s |
| Gauge fill | Spring: response 0.6, damping 0.8 |
| Number counting | Timer-based, 0.5s duration with ease-out |
| Hero zoom | Spring: response 0.35, damping 0.85 |
| Drag hover pulse | Ease-in-out repeat, 1.5s period |
| Sidebar tab switch | Spring: response 0.25, damping 0.9 |

---

## 6. Files to Modify

### New Files

| File | Purpose |
|------|---------|
| `Views/SidebarView.swift` | Narrow icon sidebar with glass material |
| `Views/StatsPanel.swift` | Right-side stats with circular gauge |
| `Views/CircularGaugeView.swift` | Reusable animated arc gauge |
| `Views/PhotoStackView.swift` | Stacked cards with fan-out logic |
| `Views/PhotoCardView.swift` | Individual Polaroid-style photo card |
| `Views/StatisticsDashboardView.swift` | Statistics overview with history table |
| `Views/OptimizationSettingsView.swift` | Settings page for optimization config |

### Modified Files

| File | Changes |
|------|---------|
| `Views/MainView.swift` | Complete rewrite — new 3-column layout |
| `Views/DropZoneView.swift` | Restyle with bold text + glass browse button |
| `Views/StatusBarView.swift` | Remove (replaced by stats panel) |

### Removed Files

| File | Reason |
|------|--------|
| `Views/ComparisonView.swift` | Before/after comparison removed per user request |
| `Views/ImageCardView.swift` | Replaced by PhotoCardView |
| `Views/ImageGridView.swift` | Replaced by PhotoStackView |
| `Views/FileListView.swift` | Replaced by StatisticsDashboardView history table |
| `Views/OptimizationJobsView.swift` | Thumbnail strip replaced by stacked cards |

### Unchanged Files

- `Views/SettingsSheet.swift` — Keep existing settings modal
- `Views/ConfigurationView.swift` — May be repurposed for OptimizationSettingsView
- All Services/, Models/, Workers/, Utilities/ — Backend unchanged

---

## 7. Implementation Stages

### Stage 1: Layout Shell
Create the 3-column layout with sidebar, main canvas, and stats panel. Wire up sidebar navigation. No animations yet.

### Stage 2: Drop Zone & Stats Panel
Implement the new drop zone design with bold text. Build the circular gauge and stats rows. Wire to JobQueue data.

### Stage 3: Photo Stack & Cards
Build PhotoCardView with Polaroid frame. Implement stacking logic. Add drop animation sequence.

### Stage 4: Fan-out & Preview
Add click-to-fan-out with staggered spring animations. Add hero preview on card click.

### Stage 5: Statistics Dashboard
Build the statistics overview page with glass cards and history table.

### Stage 6: Optimization Settings Page
Create the settings page for sidebar tab 3.

### Stage 7: Polish & Glass Materials
Apply Liquid Glass materials throughout. Fine-tune all animations. Remove old unused views.
