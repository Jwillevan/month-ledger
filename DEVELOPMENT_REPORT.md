# Month Ledger 1.1 development report

Verified 2026-11-28 (America/Denver).

## Versions and repository

Existing repository: https://github.com/Jwillevan/month-ledger. No new application or repository was created. The previous published version is 1.0.0+1, tagged v1.0.0-preview at initial commit 949cb09. There was no separate stable release or established branching convention. This additive feature release uses 1.1.0+2, development branch `codex/shopping-purchases`, then a verified merge to main and release tag `v1.1.0`. The implementation milestone is d11e66d; subsequent verification and documentation are committed on the same branch. GitHub's PR and release identify the final commit.

Release location: https://github.com/Jwillevan/month-ledger/releases/tag/v1.1.0. The release is intended for personal Android installation, retaining the previous preview signing certificate; it is not a Play Store publication.

## Implemented

- Dedicated Shopping destination, multiple indefinitely active lists and optional groups; list/group creation, rename and deletion, item editing/deletion, individual moves between lists/groups, multi-selection with bulk list moves/checking, and item/group drag reordering.
- Required item name with optional descriptive quantity, estimated item total, actual individual price, group, preferred store, existing expense category, priority and notes. Quick add hides optional fields; checking saves without financial entry or price prompts.
- Estimated total with explicit missing-price count and optional current-month category remaining/projected balances. Estimates never affect actual spending.
- Receipt completion reviews checked items, accepts merchant, local purchase date, receipt total and notes, and offers recording, non-recording or cancellation. An amount is optional when no expense is recorded. Unchecked items remain active. Direct unplanned purchases can omit both items and list creation.
- One ordinary expense per receipt by default; optional manual splits across any number of existing expense categories require positive amounts and an exact receipt-total allocation. No per-item tax or price is required. The receipt itself is never a second financial transaction.
- Persistent searchable history with date/store/category/source-list filters, quantities, optional prices, purchase metadata, category allocations and financial links. Users can review linked expenses, correct purchases, re-add selected/all items, or restore accidental completions.
- Item-category and previous preferred-store category suggestions remain editable. No separate category system or remote classifier.
- Linked corrections confirm and replace the linked expenses together. Entries opens purchase details for linked edits. Explicit deletion of a linked receipt's expenses removes the whole linked allocation after confirmation, preserves its original receipt amount and historical allocation, and updates actuals. Deleting history or lists retains financial records. Restoring items retains expenses; financial reversals require a separate correction.

## Data and migration

The existing Android SharedPreferences JSON snapshot is retained; there is no SQL database. Schema version 2 adds ordered shopping lists/items and purchase records with item snapshots and expense IDs. Version-1 snapshots/backups migrate with a default empty list; existing categories, plans, transactions and IDs remain unchanged. Version-2 backups contain the complete shopping history and progress. Older app versions cannot open schema 2.

Money calculations use integer cents and the existing strict money parser. Receipt amounts allow zero only without expense recording; financial allocations are strictly positive. Invalid splits are rejected before saving. Completion edits a deep copy, uses a stable receipt ID to reject duplicate completion, and saves all records with one synchronous native SharedPreferences commit. Failure/cancellation leaves the prior live snapshot intact. No runtime service, subscription or dependency was added; integration_test is a development-only Flutter SDK dependency.

## Automated verification

Before implementation: all 3 original tests passed.

After implementation: all 15 unit/widget tests passed (3 original, 12 new), covering exact cents and accounting, independent monthly/yearly plans, preserved existing transaction workflows, frozen table headings, v1 migration, lists/groups/items and ordering across serialization, moving/editing/check state, interrupted/cancelled staging, one/multiple-item receipts, price-free and unplanned purchases, non-expense completion, combined receipt recording, three-category splitting, invalid split prevention, idempotent retries, correct purchase month/budget totals, history/re-adding/restoration state, linked correction, historical allocation/source-list retention, invalid backup references and unsupported amounts. Collection organization tests exercise state and persistence; the primary checkout/cancellation/non-expense flows also have widget coverage.

Static analysis: no issues. `git diff --check`: passed.

Android integration: passed on a dedicated Android 16 / API 36 x86_64 emulator with the real storage bridge. The test migrates a version-1 sample with a $10.00 expense and $50.00 grocery plan, adds/checks Milk, reopens with checked progress intact, records a $34.87 grocery receipt, confirms $44.87 actual spending and preserved plan/history, opens the receipt from Entries, changes it to $35.00 with confirmation, and verifies two total entries (original plus receipt), $45.00 actual spending and correct state after reopening.

Signed upgrade verification: installed the published v1.0.0-preview APK on an isolated emulator, entered a $12.34 Housing expense using the old app, then installed the new release APK with `adb install -r`. Installation succeeded; the original $12.34 appeared in the upgraded overview and the Shopping destination was available. Release version confirmed as 1.1.0 / code 2. Shopping screen visually inspected on the emulator.

## Build and artifact

Release APK build passed with Flutter 3.47.7 / Dart 3.13.5, JDK 21, existing Gradle 8.14.3 / AGP 8.11.1 / Kotlin 2.2.20 and Android SDK 36. Minimum SDK remains 24 (Android 7), target SDK 36. The release manifest has no Internet permission. APK size is approximately 49.7 MB.

APK SHA-256: `f09efe96f3d1b4c86a8638e6b0cb4188e63dc4f3599fa7fc3d810ee0d5d89509`.

Signing certificate SHA-256: `3c1a69e0587eb63babe955fc07aa636ce0b5a4dea5f09ce5b818afe852adda19`, identical to the published preview. The original key remains outside the repository.

The host initially selected incompatible Java 25; builds used the existing original JDK 21 through Gradle's java-home option. Flutter's known development-plugin registration issue affected `--no-pub` release builds after integration testing; normal `flutter build apk --release` refreshed registration and passed. See https://github.com/flutter/flutter/issues/169336. Gradle/AGP/Kotlin future-support warnings remain; no architecture or toolchain upgrade was needed for this feature.

## Limits and deviations

- Physical phones, other Android API levels and Android file pickers were not tested in this update. Emulator integration and real signed APK upgrade were tested; unchanged backup/file-picker code retains its existing limitations.
- Quantities are descriptive; estimated prices are item totals for that quantity. Optional individual actual prices do not calculate the authoritative receipt amount.
- Budget preview uses the current local month and available item/category estimates; unpriced and uncategorised items are excluded explicitly.
- Category suggestions use existing item preferences and prior preferred-store receipts, rather than guessing categories from product names.
- Restoring accidental checklist completion does not silently reverse a recorded expense. The purchase correction workflow handles financial changes with confirmation.
- Existing local/offline storage, backup-size limit and personal-distribution signing convention are preserved. No Play Store release, bank integration or cloud sync was introduced.
- No known failing tests or unresolved identified functional defect remains. Automated coverage is strongest for accounting/persistence and the primary shopping/linked-correction workflow; not every secondary gesture was exercised on physical hardware.
