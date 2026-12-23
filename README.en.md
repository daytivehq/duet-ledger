# Duet Ledger

[한국어](README.md) · [Manual](manual/en/index.md) · [Changelog](CHANGELOG.en.md) · [Android app](android/README.md)

Duet Ledger is a personal and family budgeting app you run on your own server. Record transactions yourself, track cash, cards and bank accounts, and share selected ledgers or accounts with your family.

- Record expenses, income and transfers. Review monthly activity and statistics.
- On a phone, enter transactions with the bottom **+** button. Scope buttons for all, personal and shared records appear when you use sharing.
- Attach a receipt photo or enable [Receipt AI](manual/en/receipt-ai.md) to fill in an expense from the amount, date and payment time on the receipt.

## Getting started

**If someone gave you a server address**, open it in your browser and sign in. Ask the server operator how to join if you need an account. Once signed in, [record your first expense](manual/en/usage.md#record-your-first-expense).

**If you want to run a server**, you need Docker and Compose. The current stable version is [v0.8.3](https://github.com/daytivehq/duet-ledger/releases/tag/v0.8.3). Follow the [installation guide](manual/en/installation.md) or back up and [update an existing installation](manual/en/operations.md#updating).

## Manuals

[Installation](manual/en/installation.md) · [Usage](manual/en/usage.md) · [Updates, backup and restore](manual/en/operations.md) · [Appearance](manual/en/appearance.md) · [Offline and sync](manual/en/offline.md) · [Receipt AI](manual/en/receipt-ai.md) · [API](manual/en/api.md) · [MCP](manual/en/mcp.md) · [Troubleshooting](manual/en/troubleshooting.md)

Also available in the app's user menu → **Help and support**.

## Data storage

Records are stored in the `duet-ledger-data` volume. **`docker compose down -v` can delete your data.** Keep encrypted backups and their backup password safe. New backups need no separate key file; legacy ZIPs still need their original `master.key`. See [backup and restore](manual/en/operations.md#masterkey).

**Unsent device records are not included in server backups.** Use the cloud icon to sync or export pending work before clearing browser data or restoring the server.

[Issues and feature requests](https://github.com/daytivehq/duet-ledger/issues) · [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md)

[AGPL-3.0-only](LICENSE) · [Third-party notices](web/public/third-party-licenses.txt)
