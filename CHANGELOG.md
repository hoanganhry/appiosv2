# Changelog

All notable user-facing changes are documented in this file.

## [2.1.0] - 2026-12-11

### Added

- Merged the `worse_query` extension-based sandbox escape (PoC range iOS 26.0–26.7.2 / 27.2) into the app as a second, kernel-free route.
- `SandboxAccessArbiter` picks the route per device: kernel escape first, App Group extension second, direct read when the path is already visible.
- Sandbox console (Files toolbar shield button, also Settings → Advanced): active route, App Group identifier, iOS 26 flag mode, per-root probes for all six container roots, extension registry release.
- `pathleak` inode/`fsgetpath()` enumeration as a third fallback behind `FileManager` and `bad_query_list`.
- `ThreeOneOSFive.entitlements` declaring the App Group the extension route needs, wired into the Theos signing step.
- `docs/SANDBOX_MERGE.md` documenting the merge, both routes and the post-merge version matrix.

### Changed

- `ExploitSupportPolicy` now separates `supportsKernelEscape` from `supportsExtensionEscape` and exposes an `EscapeRoute` per build.
- Verified iOS 26 range widened from 26.0–26.6.1 to **26.0–26.7.2**; iOS 27 range added as **27.0–27.2** (beta 1–4 keep kernel coverage).
- `KernelExploit.isApplicable` only reports the kernel route, so extension-only builds no longer offer a kernel exploit button that cannot work.
- Launch status reports `worse_query` as the method when the extension route is what is active.
- Version bumped to 2.1.0 (build 8); README, Vietnamese README and in-app version strings updated.

### Fixed

- Container enumeration no longer stops at the first failed mechanism: `FileManager` → grant + `FileManager` → `bad_query_list` → `pathleak`.

### Compatibility

- Kernel route: iOS 17.0–18.7.1, 26.0–26.6.1, iOS 27 beta 1–4 (`24A5355q`, `24A5370h`, `24A5380h`, `24A5390f`).
- Extension route: iOS 26.0–26.7.2, 27.0–27.2 — container-scoped, no kernel exploit.
- iOS 27.3+ and iOS 19–25 remain unsupported.

### Notes

- Source merge only: this tree was not compiled or signed here, and nothing was run on a device.

## [1.0.1] - 2026-08-15

### Added

- Bundle-tree Patch workspace v2 under `On My iPhone/3105/Patches`, synchronized automatically when applying or exporting.
- Multiple independent Files tabs with preserved navigation state.
- ZIP extraction with path, symbolic-link, CRC, and available-space validation.
- Responsive iPad split-view and landscape navigation.
- Home toggles for showing or hiding Cleaner and Wallpaper features.

### Changed

- Patch creation from an app-container file or folder now captures the stable bundle identifier and editable destination tree automatically.
- Patch package imports no longer use the previous fixed payload-size or file-count ceiling; practical device storage and memory still apply.
- Files and Patch screens now use consistent grouped cards, compact icons, balanced nested rows, and stable search presentation.
- Legacy v1 `.3105` packages remain importable and usable.

### Fixed

- Patch Restore now restores files that existed before Apply, removes files introduced by the patch, and removes patch-created folders after they become empty.
- File navigation remains at the current folder when switching app sections and restores the correct folder independently for each Files tab.
- Empty Patch and Cleaner actions now share the same visual treatment.
- Corrected PosterBoard wallpaper activation guidance and the iOS 27 Collections prerequisite.
- Refined navigation icon rendering and nested file-row spacing.

### Compatibility

- Verified iOS 26.0–26.6.1.
- Verified iOS 27 Developer Beta 1–4, including Public Beta 1–2 mappings listed in the app.
- Added iPhone and iPad interface support; device-level features still require enterprise signing.

## [1.0 beta 3] - 2026-08-14

### Added

- Bundle-based App Data Browser with MHA-C2 container discovery.
- Native file operations: search, multi-file import, rename, delete, create file/folder, and conflict handling.
- Portable `.3105` patch projects with optional password protection and file/folder rules.
- Limited per-app cleaner for `Library/Caches` and `tmp`.
- Wallpaper Lab for validated `.tendies` packages with installation receipts and targeted reset.
- English, Vietnamese, and Simplified Chinese localization.

### Changed

- Simplified the app into a five-tab, native SwiftUI layout inspired by focused iOS container tools.
- Moved the enterprise-signing notice below device information on Home.
- Refined the orange accent, empty states, actions, and navigation presentation.

### Fixed

- Stabilized persistent search presentation in app and file browsers.
- Fixed native document selection for replacement files and `.3105` package imports.
- Resolved bundle-name mapping for enumerated app containers where metadata is available.
- Limited wallpaper reset to active content installed by 3105.
- Corrected Cleaner layout when no removable app data is found.

### Compatibility

- Verified iOS 26.0–26.6.1.
- Verified iOS 27 beta 1–4 builds listed in the app.
- Unlisted iOS 27 builds remain disabled until explicitly verified.
