# Scheduled Post Auto-Delete for Telegram iOS

[![Telegram-iOS](https://img.shields.io/badge/Telegram--iOS-13.2%20(24638bc69b)-26A5E4?logo=telegram&logoColor=white)](https://github.com/TelegramMessenger/Telegram-iOS/commit/24638bc69bd083981b178dd1e7f921eebbf7fc46)
[![Swift](https://img.shields.io/badge/Swift-5%20%7C%20XCTest-F05138?logo=swift&logoColor=white)](https://swift.org)
[![Build](https://img.shields.io/badge/Build-Bazel%20%7C%20macOS%2015%20CI-43A047)](ci/concept-scheduled-auto-delete.yml)
[![License: GPL v2](https://img.shields.io/badge/License-GPL%20v2.0-blue.svg)](LICENSE)

Set an **Auto-Delete timer per scheduled post** right inside the **Schedule Message** sheet — without changing the global auto-delete timer of the entire channel.

---

## Table of Contents

- [Why](#why)
- [What It Does](#what-it-does)
- [Architecture](#architecture)
- [Repository Layout](#repository-layout)
- [Source Files](#source-files)
- [Quick Start: Apply the Patch](#quick-start-apply-the-patch)
- [Guide 1 — Run Unit Tests Without Xcode or Bazel (macOS & Linux)](#guide-1--run-unit-tests-without-xcode-or-bazel-macos--linux)
- [Guide 2 — Build Telegram-iOS Locally on macOS (Xcode + Bazel)](#guide-2--build-telegram-ios-locally-on-macos-xcode--bazel)
- [Guide 3 — Run Automated CI on GitHub Actions (`macos-15`)](#guide-3--run-automated-ci-on-github-actions-macos-15)
- [Guide 4 — Manual QA & Simulator Testing Checklist](#guide-4--manual-qa--simulator-testing-checklist)
- [Guide 5 — Inspect & Audit the Patch Statically](#guide-5--inspect--audit-the-patch-statically)
- [Server / MTProto API (Proposed)](#server--mtproto-api-proposed)
- [Troubleshooting](#troubleshooting)
- [Verification Status](#verification-status)
- [License](#license)

---

## Why

Today Telegram gives channel admins two separate tools:
1. **Schedule Message** — choose *when* a post goes out (and optionally repeat it).
2. **Global Auto-Delete** — wipe *every* new message in the channel after a fixed period.

There is no native way to publish a **single temporary announcement** (flash sale, poll reminder, live link, event update) and have only **that** post delete itself 6 hours later while the rest of the channel stays intact.

## What It Does

1. **Hold Send → Schedule Message.** Opens the existing `ChatScheduleTimeScreen` sheet with its calendar, time picker, and Repeat row unchanged.
2. **New Auto-Delete row** (shown **only** in `.scheduledMessages` mode — `.reminders`, `.format`, `.poll`, and `.search` remain untouched), matching the exact `Repeat` row geometry and Liquid Glass popover menu:
   - **Off** *(default)*
   - **1 hour** (`3_600s`), **6 hours** (`21_600s`), **12 hours** (`43_200s`), **1 day** (`86_400s`)
   - **Custom...** — native `ComponentFlow` 3-wheel **Days / Hours / Minutes** picker, clamped between **1 minute** (`60s`) and **30 days** (`2_592_000s`).
3. **Result payload.** `ChatScheduleTimeScreen.Result` returns the new `autoDeletePeriod: Int32?` alongside `time`, `repeatPeriod`, and `silentPosting`.
4. **Live countdown pill.** Once published, `ScheduledAutoDeleteCountdownView` renders a compact circular progress ring and tabular `H:MM:SS` timer (or `Xd HH:MM:SS` for ≥24h) next to the view count:
   - **Normal** → `theme.list.itemAccentColor`
   - **Warning** (last 2 hours or ≤34% remaining) → amber (`UIColor.systemOrange`)
   - **Urgent** (last 30 minutes or ≤10% remaining) → `theme.list.itemDestructiveColor`
   - **Expired** (`remaining <= 0`) → triggers removal
5. **Standard deletion on expiration.** When the timer hits zero, `ScheduledAutoDeleteStore` marks the rule expired and returns it from `consumeExpiredRecords()` so the message can be removed through Telegram's standard deletion flow (no extra custom animations).

Built exclusively with native Telegram-iOS modules (`ComponentFlow`, `SheetComponent`, `PlainButtonComponent`, `ButtonComponent`, `GlassBackgroundView`, `MenuComponent`, `BundleIconComponent`, `PresentationTheme`). Zero third-party UI dependencies.

---

## Architecture

```mermaid
flowchart LR
    A["ChatScheduleTimeScreen<br/>(.scheduledMessages mode)"] -->|"Off / 1h / 6h / 12h / 1d / Custom..."| B["ScheduledAutoDeleteCustomPickerComponent<br/>(Days / Hours / Minutes wheels)"]
    A -->|"Result.autoDeletePeriod: Int32?"| C["ChatController"]
    B -->|"Normalized duration (60s..30d)"| A
    C -->|"setRule(peerId, messageId, publishTs, period)"| D["ScheduledAutoDeleteStore<br/>(UserDefaults JSON + injectable clock)"]
    D -->|"remainingSeconds / phase"| E["ScheduledAutoDeleteConfig<br/>(formatting, clamping, phases)"]
    E -->|"H:MM:SS + phase"| F["ScheduledAutoDeleteCountdownView<br/>(UIKit ring + tabular label)"]
    D -->|"consumeExpiredRecords()"| G["Standard Telegram deletion flow"]
```

The pure-logic core (`ScheduledAutoDeleteConfig.swift` and `ScheduledAutoDeleteStore.swift`) imports **only `Foundation`**, making it completely testable with `swift test` on macOS or Linux without UIKit, Xcode, or Bazel.

---

## Repository Layout

```text
BASE_COMMIT                                   # Pinned Telegram-iOS commit (24638bc69b, v13.2)
STANDARDS.md                                  # Coding, patch, testing, and submission rules
changes.patch                                 # Single unified diff (10 files, +1177 / -5 lines)
Sources/
  ScheduledAutoDelete/
    BUILD                                     # Bazel swift_library with -warnings-as-errors
    Sources/
      ScheduledAutoDeleteConfig.swift         # Foundation-only: presets, clamping, formatting, phases
      ScheduledAutoDeleteStore.swift          # Foundation-only: persistence + injectable store/clock
      ScheduledAutoDeleteCountdownView.swift  # UIKit circular progress ring & tabular timer pill
      ScheduledAutoDeleteCustomPickerComponent.swift  # ComponentFlow 3-wheel custom picker
  ChatScheduleTimeController/
    Sources/
      ChatScheduleTimeScreen.swift            # Full patched copy for easy side-by-side review
Tests/
  ScheduledAutoDeleteTests.swift              # 7 XCTest unit tests (no account/network required)
ci/
  concept-scheduled-auto-delete.yml           # GitHub Actions macos-15 Bazel build workflow
LICENSE                                       # GNU GPL v2.0
```

---

## Source Files

| Target path in `Telegram-iOS` | Status | Dependencies | Purpose |
| --- | --- | --- | --- |
| `submodules/TelegramUI/Components/Chat/ScheduledAutoDelete/BUILD` | **new** | Bazel `swift_library` | Declares target with `copts = ["-warnings-as-errors"]` |
| `submodules/TelegramUI/Components/Chat/ScheduledAutoDelete/Sources/ScheduledAutoDeleteConfig.swift` | **new** | `Foundation` | Presets, min/max clamping, `H:MM:SS` formatting, phase math |
| `submodules/TelegramUI/Components/Chat/ScheduledAutoDelete/Sources/ScheduledAutoDeleteStore.swift` | **new** | `Foundation` | Local `UserDefaults` persistence behind `ScheduledAutoDeleteKeyValueStore` protocol |
| `submodules/TelegramUI/Components/Chat/ScheduledAutoDelete/Sources/ScheduledAutoDeleteCountdownView.swift` | **new** | `UIKit`, `Display`, `TelegramPresentationData` | Compact circular progress ring & tabular countdown pill |
| `submodules/TelegramUI/Components/Chat/ScheduledAutoDelete/Sources/ScheduledAutoDeleteCustomPickerComponent.swift` | **new** | `UIKit`, `Display`, `ComponentFlow`, `ButtonComponent`, `PlainButtonComponent` | Native 3-wheel Days / Hours / Minutes picker overlay |
| `submodules/TelegramUI/Components/ChatScheduleTimeController/Sources/ChatScheduleTimeScreen.swift` | patched | `ScheduledAutoDelete` | Adds **Auto-Delete** row, Liquid Glass popover menu, `Custom...` overlay, and `Result.autoDeletePeriod` |
| `submodules/TelegramUI/Components/ChatScheduleTimeController/BUILD` | patched | — | Adds `//submodules/TelegramUI/Components/Chat/ScheduledAutoDelete` dep |
| `submodules/TelegramUI/Sources/ChatController.swift` | patched | `ScheduledAutoDelete` | Passes `currentAutoDeletePeriod` into `ChatScheduleTimeScreen` and persists rule in `ScheduledAutoDeleteStore.shared` |
| `submodules/TelegramUI/BUILD` | patched | — | Adds `//submodules/TelegramUI/Components/Chat/ScheduledAutoDelete` dep |
| `Telegram/Telegram-iOS/en.lproj/Localizable.strings` | patched | — | Adds 7 `ScheduleMessage.AutoDelete.*` localization keys |
| `Tests/ScheduledAutoDeleteTests.swift` | **new** | `XCTest` | Unit tests for presets, clamping, formatting, phases, and store round-trip |

### Localization keys added

```text
"ScheduleMessage.AutoDelete" = "Auto-Delete";
"ScheduleMessage.AutoDelete.Off" = "Off";
"ScheduleMessage.AutoDelete.Custom" = "Custom...";
"ScheduleMessage.AutoDelete.CustomTitle" = "Custom Auto-Delete";
"ScheduleMessage.AutoDelete.CustomDescription" = "Choose the exact time after publishing when this post should be deleted.";
"ScheduleMessage.AutoDelete.CustomApply" = "Set Timer";
"ScheduleMessage.AutoDelete.Back" = "Back";
```

---

## Quick Start: Apply the Patch

The patch targets [`TelegramMessenger/Telegram-iOS`](https://github.com/TelegramMessenger/Telegram-iOS) at pinned commit **`24638bc69bd083981b178dd1e7f921eebbf7fc46`** (Telegram 13.2).

```bash
# 1. Clone this concept repository
git clone https://github.com/ofzero79/telegram-scheduled-auto-delete.git concept

# 2. Clone Telegram-iOS at the exact pinned commit
BASE_COMMIT=$(cat concept/BASE_COMMIT)
git clone --filter=blob:none https://github.com/TelegramMessenger/Telegram-iOS.git Telegram-iOS
cd Telegram-iOS
git checkout --detach "$BASE_COMMIT"
git submodule update --init --recursive --depth 1 --jobs 8

# 3. Dry-run check first (changes nothing)
git apply --check ../concept/changes.patch

# 4. Apply the patch
git apply ../concept/changes.patch

# 5. Confirm modified and newly created files
git status --short
```

> **Tip (reverting cleanly):** To undo the patch at any time from inside `Telegram-iOS`:
> ```bash
> git apply -R ../concept/changes.patch
> ```

---

## Guide 1 — Run Unit Tests Without Xcode or Bazel (macOS & Linux)

Because `ScheduledAutoDeleteConfig.swift` and `ScheduledAutoDeleteStore.swift` depend **only on `Foundation`**, you can run all 7 XCTest cases in a few seconds with Swift Package Manager — no Xcode, no iOS Simulator, no Telegram account, and no network access required.

### Prerequisites
- **Swift 5.9+** (verify with `swift --version`)
  - macOS: included with Xcode Command Line Tools (`xcode-select --install`)
  - Linux (Ubuntu/Debian): install from [swift.org/install](https://www.swift.org/install/linux/)

### Run the tests

```bash
# From inside the cloned concept repository:
WORKDIR=$(mktemp -d)
mkdir -p "$WORKDIR/Sources/ScheduledAutoDelete" "$WORKDIR/Tests/ScheduledAutoDeleteTests"

# Copy only the Foundation-based core files and the test suite
cp Sources/ScheduledAutoDelete/Sources/ScheduledAutoDeleteConfig.swift "$WORKDIR/Sources/ScheduledAutoDelete/"
cp Sources/ScheduledAutoDelete/Sources/ScheduledAutoDeleteStore.swift "$WORKDIR/Sources/ScheduledAutoDelete/"
cp Tests/ScheduledAutoDeleteTests.swift "$WORKDIR/Tests/ScheduledAutoDeleteTests/"

# Create a minimal Package.swift in the temp directory
cat > "$WORKDIR/Package.swift" << 'EOF'
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScheduledAutoDelete",
    targets: [
        .target(name: "ScheduledAutoDelete"),
        .testTarget(name: "ScheduledAutoDeleteTests", dependencies: ["ScheduledAutoDelete"]),
    ]
)
EOF

# Execute XCTest
swift test --package-path "$WORKDIR"

# Optional: clean up
rm -rf "$WORKDIR"
```

### What gets tested (7 cases)

| Test method | What it verifies |
| --- | --- |
| `testPresetsMatchExpectedSeconds` | Presets match `[3_600, 21_600, 43_200, 86_400]` (1h, 6h, 12h, 1d) |
| `testNormalizedDurationClampsAndHandlesOff` | `nil`, `0`, negative → `nil`; `<60s` clamps to `60s`; `>30d` clamps to `30 * 86_400s` |
| `testCustomDurationAndComponentRoundTrip` | `days/hours/minutes` round-trips cleanly and respects `60s..30d` bounds |
| `testDisplayLabelsAndCountdownFormatting` | Labels (`"Off"`, `"1 hour"`, `"6 hours"`, `"30 mins"`) and timers (`"6:00:00"`, `"1:01:05"`, `"1d 01:01:01"`, `"-5" → "0:00:00"`) |
| `testPhaseTransitionsForSixHourPost` | `.normal` (`>7200s`) → `.warning` (`≤7200s`) → `.urgent` (`≤1800s`) → `.expired` (`0s`) |
| `testStorePersistenceAndExpirationConsumption` | JSON round-trip via `InMemoryKeyValueStore`, injected clock advance, single-use `consumeExpiredRecords()` |
| `testSettingOffRemovesExistingRule` | Setting `autoDeletePeriod: nil` deletes the persisted rule |

---

## Guide 2 — Build Telegram-iOS Locally on macOS (Xcode + Bazel)

### Prerequisites
- **macOS** (Apple Silicon recommended)
- **Xcode** matching `Telegram-iOS/versions.json`
- **~80–120 GB free disk space** (upstream repo, submodules, and Bazel cache)
- **16 GB+ RAM** recommended

### Step-by-step build

```bash
# Inside your patched Telegram-iOS directory (from Quick Start):

# 1. Select the Xcode version pinned by Telegram-iOS
XCODE_VERSION=$(python3 -c 'import json;print(json.load(open("versions.json"))["xcode"])')
if [ -d "/Applications/Xcode_${XCODE_VERSION}.app" ]; then
  sudo xcode-select -s "/Applications/Xcode_${XCODE_VERSION}.app/Contents/Developer"
fi
xcodebuild -version

# 2. (Optional, fast) Compile only the new module first with -warnings-as-errors
bazel build //submodules/TelegramUI/Components/Chat/ScheduledAutoDelete:ScheduledAutoDelete

# 3. Build the full app for iOS Simulator (Apple Silicon)
python3 build-system/Make/Make.py build \
  --configurationPath=build-system/template_minimal_development_configuration.json \
  --buildNumber=1 \
  --configuration=debug_sim_arm64
```

### Generate an Xcode project for interactive debugging

```bash
python3 build-system/Make/Make.py generateProject \
  --configurationPath=build-system/template_minimal_development_configuration.json \
  --xcodeManagedCodesigning
```

> **Note:** For running on a physical device or full Telegram login, configure your own `api_id` and `api_hash` in a private configuration file **outside git** (never commit credentials). See Telegram-iOS's official [`README.md`](https://github.com/TelegramMessenger/Telegram-iOS#readme) for build configuration details.

---

## Guide 3 — Run Automated CI on GitHub Actions (`macos-15`)

A ready-to-use GitHub Actions workflow is included at [`ci/concept-scheduled-auto-delete.yml`](ci/concept-scheduled-auto-delete.yml). It checks out `Telegram-iOS` at `BASE_COMMIT`, verifies and applies `changes.patch`, selects the required Xcode version, restores the Bazel cache, and compiles `debug_sim_arm64`.

### Enable it in your fork

1. Copy the workflow into `.github/workflows/`:
   ```bash
   mkdir -p .github/workflows
   cp ci/concept-scheduled-auto-delete.yml .github/workflows/concept-scheduled-auto-delete.yml
   git add .github/workflows/concept-scheduled-auto-delete.yml
   git commit -m "ci: enable macOS Bazel build workflow"
   git push
   ```
   *(If pushing via a fine-grained GitHub PAT, grant it **Workflows: Read and write** permission.)*
2. Open the **Actions** tab on GitHub → select **Concept — Scheduled Post Auto-Delete** → click **Run workflow**.

> **Expectation:** First uncached Telegram-iOS Bazel builds on `macos-15` can take a long time (the workflow uses `timeout-minutes: 300`). Subsequent runs reuse `~/telegram-bazel-cache`.

---

## Guide 4 — Manual QA & Simulator Testing Checklist

Once built and running in the iOS Simulator, walk through these checks:

### Scope & non-regression
- [ ] Hold Send → **Schedule Message** (`.scheduledMessages`) displays the new **Auto-Delete** row directly below **Repeat**.
- [ ] Other modes (`.reminders`, `.format`, `.poll`, `.search`) do **not** show **Auto-Delete** and behave identically to upstream.
- [ ] Default value is **Off**.

### Presets & Custom picker
- [ ] Tapping **Auto-Delete** opens the Liquid Glass popover menu aligned with `Repeat`.
- [ ] Selecting **1 hour**, **6 hours**, **12 hours**, or **1 day** updates the row value label immediately.
- [ ] Selecting **Custom...** opens the 3-wheel Days / Hours / Minutes picker:
  - Setting `0d 0h 0m` clamps to **1 minute** (`60s`).
  - Setting `>30d` clamps to **30 days**.
  - **Back** discards uncommitted changes; **Set Timer** applies and returns to the Schedule sheet.
- [ ] Re-opening the menu and selecting **Off** clears the timer (`Result.autoDeletePeriod == nil`).

### Persistence & visual verification
- [ ] Scheduling a post with a timer writes the rule into `ScheduledAutoDeleteStore.shared` (`UserDefaults`).
- [ ] Force-quitting and relaunching the app preserves saved rules until expiration.
- [ ] Check **Day**, **Night**, and **Tinted** themes — all text/chrome uses `PresentationTheme` tokens (no hardcoded dark/light chrome colors).
- [ ] Check **Dynamic Type** (largest accessibility sizes) and **RTL** layout mirroring.
- [ ] Countdown pill color phases (when wired to bubble status line):
  - `>2h` remaining → `theme.list.itemAccentColor`
  - `≤2h` (or `≤34%`) → `UIColor.systemOrange`
  - `≤30m` (or `≤10%`) → `theme.list.itemDestructiveColor`

---

## Guide 5 — Inspect & Audit the Patch Statically

You can audit the patch on any OS (Linux, macOS, Windows/WSL) without Swift or Xcode:

```bash
# List all 10 files touched by the patch
git apply --stat changes.patch

# Count total additions / deletions
git apply --numstat changes.patch

# Confirm the pinned upstream commit hash
cat BASE_COMMIT

# Quick safety audit: check for force unwraps (!), try!, or accidental secrets
grep -rnE '\btry!\b' Sources/ScheduledAutoDelete/Sources/ || echo "OK: no try!"
grep -rnE 'api_hash|api_id|github_pat_|ghp_' Sources/ Tests/ ci/ || echo "OK: no secrets"

# Inspect all added localization keys
grep -E 'ScheduleMessage\.AutoDelete' changes.patch

# Inspect the Bazel target definition
cat Sources/ScheduledAutoDelete/BUILD
```

---

## Server / MTProto API (Proposed)

This prototype persists per-post rules on-device via `ScheduledAutoDeleteStore` because Telegram's official server does not yet accept a per-message TTL paired with `schedule_date`. A production rollout would extend MTProto so expiration executes server-side across all devices:

| Layer | Proposed change |
| --- | --- |
| `messages.sendMessage` / `messages.sendMedia` | Optional `auto_delete_period:int` flag valid when `schedule_date` is set (seconds after publication) |
| `Message` / `MessageAction` | Optional `auto_delete_at:int` Unix timestamp so every client renders the exact synced countdown ring |
| Server scheduler | Delete the published post automatically when `now >= auto_delete_at` and emit `updateDeleteChannelMessages` |

---

## Troubleshooting

| Issue | Cause | Fix |
| --- | --- | --- |
| `git apply --check` fails with hunk/context errors | Applied on a different `Telegram-iOS` commit | Checkout the exact commit in `BASE_COMMIT` (`24638bc69bd083981b178dd1e7f921eebbf7fc46`) |
| `swift test` complains about `UIKit` or `Display` | Copied the UI view files into the SwiftPM target | Copy **only** `ScheduledAutoDeleteConfig.swift` and `ScheduledAutoDeleteStore.swift` (see [Guide 1](#guide-1--run-unit-tests-without-xcode-or-bazel-macos--linux)) |
| Xcode version mismatch during Bazel build | Default macOS Xcode differs from `versions.json` | Run `sudo xcode-select -s "/Applications/Xcode_<version>.app/Contents/Developer"` |
| GitHub PAT push rejected on `.github/workflows/` | Token missing `Workflows: Read and write` scope | Enable the `Workflows` permission on the fine-grained PAT or run the workflow manually after uploading via GitHub UI |
| Full `Make.py build` runs out of disk or takes hours | First uncached Bazel build of Telegram-iOS is large | Ensure 80–120 GB free disk, keep `~/telegram-bazel-cache`, or compile just `//submodules/TelegramUI/Components/Chat/ScheduledAutoDelete:ScheduledAutoDelete` first |

---

## Verification Status

- **Verified:**
  - `changes.patch` applies cleanly with `git apply --check` against the exact upstream files from commit `24638bc69b` (10 files, +1177 / -5 lines).
  - **All 7/7 `ScheduledAutoDeleteTests` XCTest cases compiled with zero warnings and passed on Linux (`swift:6.0-jammy`, Swift 6.0.3)** via SwiftPM in `0.008s`:
    - `testPresetsMatchExpectedSeconds`
    - `testNormalizedDurationClampsAndHandlesOff`
    - `testCustomDurationAndComponentRoundTrip`
    - `testDisplayLabelsAndCountdownFormatting`
    - `testPhaseTransitionsForSixHourPost`
    - `testStorePersistenceAndExpirationConsumption`
    - `testSettingOffRemovesExistingRule`
  - Pure Swift core (`ScheduledAutoDeleteConfig.swift`, `ScheduledAutoDeleteStore.swift`) depends only on `Foundation` and is isolated for standalone XCTest execution.
  - Static audit completed for balanced braces, imports, `[weak self]` captures, explicit access control, and no force unwraps or secrets.
- **Not verified yet (requires macOS / Xcode):**
  - Full Bazel Simulator compile (`debug_sim_arm64`) of UIKit/ComponentFlow files and `Telegram-iOS` integration (workflow ready in [`ci/concept-scheduled-auto-delete.yml`](ci/concept-scheduled-auto-delete.yml)).
  - Live runtime layout check on iOS Simulator across Day/Night themes, Dynamic Type sizes, and RTL.
  - Binding the assigned server `MessageId` after send and rendering `ScheduledAutoDeleteCountdownView` inside the message bubble status line.

---

## License

Consistent with [Telegram for iOS](https://github.com/TelegramMessenger/Telegram-iOS), these changes are released under the **GNU General Public License v2.0**. See [`LICENSE`](LICENSE).
