# Changelog

[한국어](CHANGELOG.md)

## 0.8.4 · 2026-12-28

- Fixed a black screen when opening receipt photos in the Android app. Tap to zoom in or fit the photo to the screen. Press Back to return without losing edits.
- Aligned the mobile account creation button with the left edge of the account cards.
- The web and Android apps now hide offline options when offline use is disabled. Re-enable it to see your previous settings.

## 0.8.3 · 2026-12-23

- Scope buttons now appear by default when you have a shared ledger or account. Override this in Settings → Page layout.
- Mobile Quick entry defaults to the bottom + button. You can also choose the top or both positions. Page descriptions use the full width and the main mobile pages hide the footer.
- Android connection settings now show both the app and server versions.

## 0.8.2 · 2026-12-23

- Read the transaction or approval time from receipts and save hours and minutes when available.
- Automatic receipt processing runs in the current tab while you navigate or use Quick entry. Open the notification to review results or errors.
- Matched the sizes of the Add receipt and Quick entry buttons.

## 0.8.1 · 2026-12-23

- Improved Korean receipt processing. Keep readable fields, see which details need input and retry using a higher resolution copy of the same photo.
- Pause automatic saving for detected discounts, cancellations and unverified totals. Retries always require review.

## 0.8.0 · 2026-12-22

- Administrators can set the Ollama address, discover local vision models and diagnose connection failures. Added an optional socket bridge for native Ollama on Fedora.

## 0.7.0 · 2026-12-22

- Separated Add receipt from Quick entry. After an administrator connects AI, opt in under Receipt processing to show the button. Set your save mode, payment account, category suggestions, duplicate checks and photo retention.

## 0.6.0 · 2026-12-22

- Added optional receipt analysis and automatic saving for new expenses. Enable it in Administration. Identical photos in the same account require review.

## 0.5.0 · 2026-12-19

- Added the Android app source and instructions for building a test APK. The app connects to an existing Duet Ledger server over HTTPS on Android 8.0 or later and adapts to the available window width on phones and tablets.
- Take or select receipt photos through Android. Save CSV and JSON exports, backups and device-local pending records to a location of your choice using Android's file picker.
- File saving in the Android app requires server version 0.5.0 or later. Existing accounts and transactions stay on the same server, and the storage schema remains at version 8.

## 0.4.0 · 2026-11-15

- Configure a backup password to encrypt manual, scheduled and pre-restore backups (.zip.age), including their recovery key. New backups restore two-factor authentication without a separate master.key; legacy ZIP/key restoration remains supported. Password changes affect future backups only.
- Transactions with receipts can now change accounts while preserving attachments, updating balances and applying destination-account access permissions.
- Encrypted restoration stages files on the data volume to avoid Docker's small `/tmp` limit. The restored directory is published only after validation and internal-key rotation succeed.
- **After upgrading, configure a backup password of at least 12 characters in Administration → Backup and restore. New manual and automatic backups require this setup.** Store the password safely and keep the original master.key for any legacy ZIP backups.
- Storage schema remains at version 8. Existing production data and backup files are not automatically converted.

## 0.3.1 · 2026-11-04

- Added spacing between ledger save and delete buttons.
- Added expandable API account IDs with copying in account details and settings.

- Updated repository links and the default Docker image location to `daytivehq/duet-ledger`, with migration guidance for existing installations.

## 0.3.0 · 2026-10-30

- Added per-browser offline storage: seven recent days by default, optional 30/90 days, 30-day retention of viewed historical records and individually pinned records.
- Added cached search, viewing and totals, plus a durable outbox for new transactions, edits and attached photos. Operations synchronize when the app reconnects. Account balances remain the last confirmed server values.
- A cloud indicator shows server connectivity, pending counts, errors, exports and cancellation. Conflicts, revoked access and restored datasets retain pending work without overwriting server changes.
- Retry identifiers prevent duplicates after lost responses or multiple-tab synchronization. Storage is isolated by account and excludes passwords, session tokens and CSRF secrets.
- Storage schema remains at version 8. **Server backups do not contain device-local pending work.** Sync or export before clearing browser data or restoring the server.
- Added Korean/English offline, troubleshooting and update/recovery guidance, plus automated browser regression coverage. Background upload while the app is closed is not guaranteed; offline reopening requires HTTPS.

## 0.2.0 · 2026-10-29

- Account opening balances become transactions dated at account creation: positive amounts are income and negative amounts are expenses. View, edit, trash and restore them like ordinary entries. Zero amounts create no entry.
- Existing opening balances are converted without changing balances. **Historical income/expense totals change.** Very large amounts are split within the existing per-transaction limit.
- Clarified account archiving/deletion, improved spacing, and replaced typed account-name confirmation with Confirm/Cancel.
- Added permanent deletion and empty-trash actions for records and accounts. **Permanent deletion cannot be undone.** Only owners of every involved account may purge a record; account purging cannot remove another account's transfer history or balance.
- Save quick entries and transaction edits with Ctrl+Enter, or Command+Enter on Mac.
- **Storage upgrades automatically to schema 8.** Save an operational backup and the original master.key before updating. Existing backups may retain copies of permanently deleted data.
- Added administrator backup creation/download and web restoration with a preview, reauthentication, an automatic pre-restore backup and transactional rollback on failure.
- Administrators can securely download `master.key` after reauthentication. Backups from another server use their original key for import while retaining the installed key. Updated Korean and English recovery guides.

## 0.1.1 · 2026-10-28

- Slow request bodies and response transfers no longer hold the shared data lock. Authentication and sharing permissions are checked again before saving.
- Account-scoped API/MCP category lookups exclude categories found only in other accounts. Failed uploads count toward API limits and appear in request history.
- Sign-in/registration bodies and ordinary temporary-file usage are bounded. Successful sign-ins no longer consume the failure budget; only explicitly trusted proxies can supply client IPs.
- New sessions preserve the chosen sign-in duration after password and two-factor changes. Signing out all devices ends web sessions; app passwords are revoked separately.
- Fixed statistics grouping for category codes/names containing special characters, required MCP category input, and account/balance query efficiency.
- Added account-access review, personal entry favorites and recent-entry reuse.
- Improved full-screen mobile forms, Back navigation, background scrolling and layout. Browser preferences control page headings, quick-entry buttons, colors and text size.
- Updated Korean/English UI and manuals, including shared CSS/font instructions and a sample.
- **Updating from 0.1.0 automatically upgrades storage schema 6 to 7.** Save an operational backup and the original `master.key` first. Switching only to an older image is not a safe rollback.

## 0.1.0 · 2026-10-25

- First release without a prerelease suffix, with matching app, OpenAPI and Docker image versions.
- Published AMD64/ARM64 images and image-based Docker Compose installation, with separate development configuration.
- Added Korean/English installation, usage, API/MCP and operations manuals.
- Updates from alpha.12 preserve the existing schema, accounts, transactions, sharing and app passwords.

Earlier prerelease history is retained in the [Korean changelog](CHANGELOG.md).
