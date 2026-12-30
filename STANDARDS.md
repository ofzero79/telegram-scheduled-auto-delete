# Project Standards & Submission Rules (`@designers` / Telegram-iOS)

Derived directly from `https://t.me/designers/266` and five accepted repositories published in `@designers` (`telegram-schedule-by-dial`, `Telegram-WordBan`, `Telegram-Video-Favorites`, `telegram-story-ai-edit`, `telegram-stream-quality`).

## 1. Upstream Target & License
- **Base repo:** `https://github.com/TelegramMessenger/Telegram-iOS`
- **Pinned commit:** `24638bc69bd083981b178dd1e7f921eebbf7fc46` (Telegram 13.2, Nov 3, 2026) — recorded in `BASE_COMMIT`.
- **License:** GNU GPL v2.0 (matching `Telegram-iOS`).

## 2. Repository Layout Standard
```text
BASE_COMMIT
LICENSE
README.md
STANDARDS.md
changes.patch                 # Single clean git diff against BASE_COMMIT
Sources/                      # Full copies of new & patched Swift files for review
Tests/                        # Pure-logic unit tests (no account/network required)
ci/                           # GitHub Actions macOS workflow to compile & test
Media/
  demo.mp4                    # Feature walkthrough video
  preview.jpg                 # Poster frame
```

## 3. Native Telegram-iOS Reuse (Zero Third-Party UI)
- Build exclusively with Telegram's existing modules and components:
  - `ComponentFlow`, `SheetComponent`, `PlainButtonComponent`, `ButtonComponent`, `GlassBackgroundView`, `MenuComponent`, `BundleIconComponent`, `UndoOverlayController`.
  - Reuse `PresentationTheme` tokens (`actionSheet.primaryTextColor`, `list.itemBlocksSeparatorColor`, `contextMenu.primaryColor`, `list.itemCheckColors`, `list.itemDestructiveColor`, etc.) — no hardcoded colors for chrome.
  - Keep transitions minimal and native — no extra custom animations; message expiration uses Telegram's standard deletion flow.
  - Follow `ChatScheduleTimeScreen.swift`'s exact `Repeat` row & `RepeatMenuComponent` geometry (`sideInset = 39`, `itemHeight = 40`, `leftInset = 60`, `rightInset = 40`, `Font.regular(17)`).

## 4. Strict Swift & Bazel Quality Rules
- Every new Bazel `swift_library` includes `copts = ["-warnings-as-errors"]`.
- Explicit access control (`public`, `internal`, `private`) on all declarations.
- `[weak self]` in every escaping closure; no force unwraps (`!`) or `try!` in feature code.
- Keep `Equatable` implementations exact on all `Component` structs so updates don't drop state.
- Mirror upstream indentation (4 spaces) and explicit `self.` usage in UIKit/ComponentFlow views.

## 5. Minimal Surgical Patch
- Isolate feature code in its own dedicated module (`submodules/TelegramUI/Components/Chat/ScheduledAutoDelete/`).
- Touch only the minimum upstream files required:
  - `submodules/TelegramUI/Components/ChatScheduleTimeController/Sources/ChatScheduleTimeScreen.swift`
  - `submodules/TelegramUI/Components/ChatScheduleTimeController/BUILD`
  - `submodules/TelegramUI/Sources/ChatController.swift`
  - `submodules/TelegramUI/BUILD`
  - `Telegram/Telegram-iOS/en.lproj/Localizable.strings`
- Preserve all existing modes (`.reminders`, `.format`, `.poll`, `.search`) unchanged; show **Auto-Delete** only for `.scheduledMessages`.

## 6. Localization Rule
- Every user-facing string must live in `Telegram/Telegram-iOS/en.lproj/Localizable.strings` using `ScheduleMessage.AutoDelete.*` keys.

## 7. Honest Backend / MTProto Contract
- Because Telegram's official server does not yet accept a per-message TTL paired with `schedule_date`, store expiration schedules locally in `ScheduledAutoDeleteStore` (behind a protocol with injectable `Date` provider).
- Document the exact proposed MTProto schema in `README.md` (same pattern as `Telegram-WordBan`).

## 8. Testability
- Keep timer math, preset clamping, countdown phase transitions, formatting, and persistence free of UIKit/TelegramCore runtime singletons so `Tests/ScheduledAutoDeleteTests.swift` runs cleanly with XCTest.

## 9. Security & Privacy
- Never commit API IDs, hashes, phone numbers, session tokens, or real user data.

## 10. Honest Verification & Media Credits
- `README.md` must explicitly separate **Verified** vs **Not Verified** items.
- Clearly label whether `Media/demo.mp4` is a concept render or an Xcode Simulator screen recording.
- Before packaging, always verify `git apply --check changes.patch` against the exact fetched upstream files at `BASE_COMMIT`.
