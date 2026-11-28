# Shopping storage and accounting

Month Ledger retains its single JSON snapshot in Android SharedPreferences (`ledger`, key `data`). There is no SQL database. Schema version 2 adds `shopping` containing ordered `lists`, ordered `items`, and `purchases`. Version-1 snapshots are accepted with an empty default shopping list; subsequent saves include the new schema. Older apps cannot read schema 2: export a version-1 backup before updating if a downgrade may be needed.

Lists have stable IDs and ordered optional group names. Items retain source list ID, group, optional quantity text, estimated item total, actual individual price, store, existing expense category ID, priority, notes and checked status. Estimates and actual individual prices are integer cents; quantity is descriptive and does not multiply estimates. An estimated item total should include the desired quantity. Optional item prices do not determine receipt totals.

Purchases retain snapshots of purchased items, receipt metadata and expense IDs. History items retain their source list ID even when that list is deleted. Re-adding creates new unchecked item IDs. Restoring moves snapshots back into active lists without changing financial records; the user can separately correct the receipt if a financial reversal is needed.

Completion edits a deep copy of the entire budget. Split categories must be existing outgoing categories, allocations must be positive integer cents, and their sum must exactly equal the authoritative receipt total. A single-category receipt makes one ordinary Entry; a split makes only its allocated Entries, with no extra parent financial transaction. Purchase IDs make retries idempotent. The UI disables completion while saving. One synchronous native SharedPreferences commit persists checklist removal, purchase history and expenses together; the live state changes only after success. Cancellation and failed saves leave the prior snapshot intact.

Budget calculations are unchanged: Entries feed actuals based on their purchase date, plans remain independent, and history and estimated prices do not contribute to actuals. The optional preview uses the current local calendar month, excludes unpriced/uncategorised items and shows category projections.

Corrections of linked purchases require confirmation and replace all linked Entries in the same saved snapshot. Entries opens the purchase details for linked edits. Deleting a linked expense asks to remove all of that receipt's linked expenses, retaining the original receipt total and history. Deleting history detaches the remaining ordinary Entries without removing them. Deleting lists never removes receipts or financial records. No silent cascade deletes financial records.

Suggestions use an item's existing expense category, or a previous same-store purchase when the item has a preferred store; the user can override the category. There is no external product classifier, store database or network call.

## Verification

Run `flutter test`, `flutter analyze`, `flutter build apk --release`, and, on an isolated test emulator, `flutter test integration_test/purchase_test.dart -d <device>`. The integration test writes a fresh sample version-1 budget to the app's real storage: use a test device, since it replaces that device's Month Ledger data. It exercises migration, a persisted checklist, receipt recording, preserved prior expenses/plans, history and reopening.

Release builds must set `MONTH_LEDGER_KEYSTORE` to the original preview keystore to remain update-compatible. Keep key material outside the repository. Use JDK 21 for Gradle 8.14.3; if Flutter discovers a different Android Studio JDK, set Gradle's `org.gradle.java.home` for the build environment.

Historical allocation amounts and source list names remain available after linked expenses or source lists are removed. History is reference data and never contributes to financial totals.

With Flutter 3.47.7, use the normal release command including package refresh; --no-pub can leave integration_test in GeneratedPluginRegistrant while Gradle excludes it. See https://github.com/flutter/flutter/issues/169336. Run Flutter builds and package-generation commands sequentially.
