# NestClean Design System — 「松烟墨 × 青瓷釉 · Obsidian Ink & Celadon」

NestClean combines calm, museum-grade mineral restraint with full-width native macOS behind-window vibrancy (`NSVisualEffectView(.behindWindow, .followsWindowActiveState)`).

## 1. Original Identity & Mineral Color System (`Sources/DesignTokens/DesignTokens.swift`)

- **Zero Neon Glows / Zero Borrowed Silhouettes**:
  - Unified native macOS window (`18pt` rounded glass, real traffic lights, native shadow).
  - **Dark (`Obsidian Slate`)**: `#161A1E @ 89%`, subtle `white @ 4.2%` Bento tiles, `white @ 7.5%` hairlines.
  - **Light (`Rice-Paper Porcelain`)**: `#F5F6F3 @ 91%`, crisp `white @ 74%` Bento tiles, `black @ 7.5%` hairlines.
- **Primary Action CTA**: Solid tactile Porcelain Ivory (`#F2F3EE` + Ink label) in Dark Mode, Obsidian Ink (`#181C20` + White label) in Light Mode — zero colored outer neon shadows.
- **Low-Saturation Mineral Semantics**: Celadon (`#63BAA6` / `#2A8A78`) · Slate Blue (`#6B9EC8` / `#3B74A6`) · Warm Sand (`#C89D6C` / `#A8763E`) · Mist (`#5C6670`).

## 2. Original Navigation & Full-Width Architecture

- **Left-Aligned Text Tab Strip**: `概览 · 清理 · 照片 · 应用 · 备份` (`⌘1`–`⌘5`) right beside native traffic lights with a crisp `2pt` Celadon underline and `‹`/`›` (`⌘[`/`⌘]`) history stack — dedicating 100% of the `1120pt` viewport width to content and photo walls.
- **Living Physical iPhone Home Screen Mirror (`LiveiPhoneDeviceView`)**: Displays the connected iPhone's real 4×4 + 4-icon Dock of actual installed iOS App PNG icons fetched via `springboardservices`, paired with a serene Bento matrix and honest hardware-accurate USB capability popovers.
- **Precision Hardware Diagnostics (`HardwareDiagnosticsModalView`)**: Centered 2-column medical-grade report covering real battery mAh design/nominal capacity, cycle count, temperature, USB hardware ceiling, and one-click text copy.
- **Darkroom Triage & Confirmation Wall (`CinemaReviewOverlayView`)**: Pure `#000000` 2×2 multi-shot comparison (`Space`/`K`/`D`) ending in a "Review before deleting" confirmation summary.
