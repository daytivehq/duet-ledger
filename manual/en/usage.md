# Basic usage

[Manual home](index.md) · [App passwords and API](api.md)

## Record your first expense

1. Open **Accounts → Create account**. For example, name the account **Everyday card** and choose your currency. Leave the opening balance at zero if you only want to track new transactions.
2. Select **Quick entry** on desktop or the bottom **+** on your phone.
3. Choose **Expense**, enter **Coffee** and an amount, and select **Everyday card**. Check the date, time and category, then save the record.
4. Open **Ledger** to find the record and **Statistics** to see spending by category.

Your personal ledger is ready for individual use. For a household budget, see [Sharing and invitations](#sharing-and-invitations).

## Ledgers and accounts

One user account can use multiple ledgers. Personal ledgers start private; shared ledgers are accessible to invited and approved members. You can also share selected accounts from a personal ledger.

1. Use the ledger picker at the upper left, or at the top on mobile.
2. Open **Accounts → Create account** to add a bank, cash, card or loan account.
3. Set its currency and opening balance. Opening balances are recorded as income at account creation. Enter unpaid card balances and loans as negative amounts to record them as expenses. Zero creates no transaction.
4. Use **Settings → Manage ledgers** to create, edit, reorder or restore ledgers.

Selecting a ledger restricts accounts and quick-entry destinations to that ledger. All ledgers combines accounts you can access.

To change an opening balance, select the account's creation month or year, search for **Opening balance** in the ledger and edit that transaction. Opening money is not counted twice. Updating to 0.2.0 converts existing opening balances into transactions at account creation: **current balances stay the same, but historical income/expense totals change.** Very large openings are split within the transaction amount limit.

## Transactions and receipts

Open **Quick entry**, select Expense, Income or Transfer, and enter the amount, description, account, date/time and category. Date and time are filled when the dialog opens and can be changed. Check the privacy notice before saving.

- Income and expenses have separate categories. Ledger owners manage names, order and deletion in **Settings → Manage categories**.
- Transfers currently require accounts in the same currency. They are excluded from income and expense totals. Switch to All ledgers for transfers across ledgers.
- Receipts support JPG/PNG up to 5MB and 16 megapixels. Convert HEIC first.
- In the Android app, tap a receipt photo to open it in the app. Tap again to zoom in or fit it to the screen. Press Back to close the photo and keep your edits.
- View and download photos in transaction details. Remove attachments in the edit dialog and save the change. **Removing an attachment has no separate restore action.** Restoring a trashed transaction is different.
- Restore deleted transactions in **Settings → Transaction trash**. Archiving an account keeps records and prevents new entries. Deleting an account moves it to the trash and stops shared access.

On mobile, entry, transaction details and management dialogs fill the screen. Use the header Back button or browser Back to return with your filters and scroll position preserved. Month selection remains a small dialog, and desktop dialogs stay centered. Leaving a changed entry or transaction edit asks whether to discard it; cancelling keeps the form. You cannot leave while saving. Reload and tab-close warnings depend on browser support; drafts are not stored automatically.

Close dialogs with Close, Escape or browser Back. Clicking outside does not close them. `Q` opens Quick entry; `/` focuses search. Those two shortcuts are ignored while typing. In quick entry and transaction edits, **Ctrl+Enter** saves the form; Mac also supports Command+Enter. Required-field validation still applies.

### Receipt AI

[Provider examples and receipt analysis guide](receipt-ai.md)

After an administrator connects a provider in **Manage → Receipt AI**, enable **Settings → Receipt processing**. Select **Add receipt** or the mobile camera button to analyze a photo immediately. Quick entry only attaches photos.


## Archive, trash and permanent deletion

Account **archiving** and **deletion** both retain existing records. Archiving prevents new entries. Deletion hides the account and records and stops shared access. Moving an account to the trash now uses Confirm/Cancel without typing its name.

- **Settings → Transaction trash**: open a record for **Delete permanently**, or use **Empty trash in current view**. Emptying applies to all matching pages within the current dates, search and account filters. Only records whose every account you own are removed; other owners' records are skipped.
- **Settings → Deleted accounts**: delete an account permanently or empty account trash. This removes the accounts, their records, photos and sharing references.
- An account with a transfer linked to another account cannot be purged alone. If you own both accounts and both are trashed, empty them together. This protects the counterpart's balance.

**Permanent deletion cannot be undone.** Review the confirmation before proceeding. Existing backups may retain copies, and minimal audit/retry-prevention metadata remains. API/MCP deletion still moves records to trash; permanent deletion is available only through the web app.

## Favorites and recent entries

Expand **Favorites and recent entries** in Quick entry to reuse common input.

- Fill in the amount, description, account, category and notes, then choose **Save current entry as favorite**. Favorites belong to your account, with up to 100 entries. This does not create a transaction.
- **Recent entries** shows up to 20 of your own latest transactions that you can currently enter again. Use the adjacent add button to save one as a favorite.
- Loading input sets the date and time to now. Foreign amounts use your current configured exchange rate; review the result. Receipts are not copied.
- Loading does not save a transaction. Review the draft, then choose **Save record** to create a new transaction.
- The selected ledger limits the available accounts. Transfers require write access to both accounts. Archived, deleted or no-longer-writable accounts are hidden.
- Removing a favorite keeps transaction records. Favorites are included in server backups, but not CSV/JSON data exports.

## Search and statistics

Choose day/week/month/year and list/calendar views. Click the month heading to jump to another year/month, or select This month.

Search matches descriptions, category labels, notes, author names and usernames. Combine account, transaction-type and date filters. Totals include all matching transactions, not just the current page. Insights shows daily trends and expenses by category.

Recorded balances use saved transactions, including opening entries. They do not synchronize automatically with a bank.

## Sharing and invitations

**User registration invitations** and **account/ledger sharing invitations** are different. Registering a new user does not expose existing financial records.

1. The administrator enables registration or creates a user invitation.
2. The owner opens **Settings → Manage sharing**, chooses an account or an entire shared ledger, sets a role and creates an invitation.
3. The recipient accepts using their own account.
4. The owner verifies the accepting username and approves access.

| Role   | Access                                                                   |
| ------ | ------------------------------------------------------------------------ |
| Owner  | Manage accounts, members, sharing, ledger settings and financial records |
| Editor | Read, create, update and delete transactions in allowed accounts         |
| Viewer | Read allowed records                                                     |

Editing or deleting a complete transfer requires edit access to both accounts. Other private accounts and hidden transfer counterparts are not exposed. Shared access includes previous transactions, balances, notes and receipts. Downloaded copies cannot be recalled after sharing ends. The app does not provide end-to-end encryption against an operator who can directly access the server files and database.

A user may have access through both direct account sharing and ledger membership. Removing one grant leaves other grants effective. Transfer ownership or leave sharing in Settings without deleting original records.

Open **Settings → Sharing → Review my account access** to see your effective role and access paths for each account. Whole-ledger and direct-account grants combine using the highest permission. Removing one path leaves access through other remaining paths.

## Currencies and exchange rates

**Settings → Display currency** controls totals and defaults for new accounts; it does not change existing account currencies or amounts. Set a **Default quick-entry account** separately.

Open **Additional currencies and exchange rates → Manage → Add currency** to register multiple currencies and review or enter rates. Optional lookup sends only currency codes to Frankfurter. Actual card rates and fees require your review.

For a USD purchase on a KRW account, the app stores the original amount, applied rate and KRW account amount. Changing rate settings does not rewrite saved payments. Views convert with saved rates. Without a rate, a currency is displayed at its original amount and excluded from converted totals.

## Account, appearance and data transfer

The user menu opens Account settings and Settings. Account settings includes your name, password, two-factor authentication and app passwords. Signing out all devices ends web sessions only. Revoke API keys separately on the App passwords screen. Changing password/security settings still revokes API keys. Store recovery codes separately.

Choose Korean or English. Personal text size (90–150%), colors and brightness apply in the current browser. Only administrators upload shared CSS/WOFF2 files, which apply to all signed-in users.

**Account-wide preferences** groups language, time zone, display currency, default account, introduction cards and exchange rates. **Display settings for this browser** groups brightness, theme colors, layout, text size and background colors. Account-wide values apply on your other signed-in devices; browser display preferences are stored in this browser.

In **Settings → Page layout**, scope buttons appear by default when you share a ledger or account. Choose Always show or Always hide to override this in the combined view. Mobile quick entry defaults to the bottom and can also appear at the top or in both places. You can change the floating button side and toggle page headings. These preferences belong to this account in the current browser. The default font scale is 100%; existing custom scales are preserved.

Select **Keep me signed in for 30 days** on the sign-in screen for a 30-day session. Otherwise, a browser-session cookie is used with a maximum server lifetime of seven days. Browser session restoration may restore the cookie after windows close. Sign-out, security changes and sign-out on all devices still apply. Password and two-factor changes preserve your selected persistence policy. Sessions carried over from 0.1.0 lack that choice; sign in again once to record it.

CSV export follows the current filters. JSON export is for moving records across all dates, without photos, login details or sharing permissions. Preview imports before applying. **A complete server restore requires an encrypted backup and its backup password. Legacy ZIPs require their original `master.key`.** See [Operations](operations.md).

Shared CSS and fonts are administrator-only. See the [appearance guide](appearance.md) for the CSS sample, font uploads and interface recovery.

Configure [offline storage and synchronization](offline.md) for this browser. Use the cloud icon for connection state and pending operations.
