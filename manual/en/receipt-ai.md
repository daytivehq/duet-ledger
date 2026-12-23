# Receipt AI setup and usage

[Manual home](index.md) · [Provider setup](#provider-setup) · [First receipt](#first-receipt) · [Automatic saving](#automatic-saving) · [Troubleshooting](#troubleshooting)

Use one photo to fill in the description, date, amount, currency and category for a new expense. An administrator sets up the connection once. If you can add expenses to an account and AI is enabled, start with [First receipt](#first-receipt).

## Provider setup

Open **Manage → Receipt AI**, select a provider, enter its settings and choose **Save receipt AI settings**. You can leave the external API and MCP disabled. No Duet app password is needed.

| AI provider | Example vision model ID | What you need |
| --- | --- | --- |
| OpenAI | `gpt-5.4-mini` | [OpenAI API key](https://platform.openai.com/api-keys) |
| Gemini | `gemini-3.6-flash` | [Google AI Studio API key](https://aistudio.google.com/apikey) |
| Ollama | `gemma3:4b` | A reachable Ollama server with the model installed |
| OpenAI compatible | Model ID from your provider | Server base URL and a key if required |

These IDs are examples. Choose a model that accepts images and is available to your account. Enter the exact ID from the provider.

### OpenAI and Gemini

1. Use the key link above to create a key for your project. Check its quota and billing settings.
2. Enter the vision model ID and paste the key without a `Bearer` prefix. Duet supplies the URL.
3. Save and select **Test connection** to send a generated image. Fees may apply. Then enable receipt processing in your own settings to try a receipt.

See the [OpenAI model reference](https://developers.openai.com/api/docs/models/gpt-5.4-mini), [Gemini model reference](https://ai.google.dev/gemini-api/docs/models/gemini-3.6-flash) and [Gemini compatibility guide](https://ai.google.dev/gemini-api/docs/openai).

### Ollama

1. Select **Manage → Receipt AI → Ollama** to discover installed models automatically. No key is needed. After editing the address, select **Refresh models**.
2. Select a **Vision model ID**. If both `qwen3.5:4b` and `qwen3.5:9b` are present, start with 4B. Only local models reporting image input appear. Embedding-only and cloud models are excluded.
3. Select **Save receipt AI settings → Test connection**. Discovery only reads metadata. The test runs inference on a sample image. Saving a different server address resets individual receipt preferences.

| Installation | Ollama server address |
| --- | --- |
| Native Ollama with the dedicated socket configured | Use **Restore default address** and check for `unix:///run/duet-ollama/ollama.sock` |
| Native Ollama accepting requests from Docker | `http://host.docker.internal:11434` |
| Ollama service named ollama on the same Docker network | `http://ollama:11434` |
| A different machine on the private network | Substitute the actual address, for example `http://192.168.1.20:11434` |

**Native installation** · Inside Docker, `127.0.0.1` refers to the container. Changing the host name alone cannot reach a loopback-only host service. For Fedora development, follow `scripts/ollama/README.md` in the source to set up a private socket without opening a network port. The socket requires server-side setup.

**Docker installation** · Join both containers to the same user-defined network. Use the Ollama service name and internal port. The web port for Duet is separate.

**Empty list** · Run `ollama list` and `ollama show qwen3.5:4b` on the Ollama server to check the name and the `vision` capability. If needed, install an [example vision model](https://ollama.com/library/gemma3:4b) with `ollama pull gemma3:4b` and refresh. Duet checks the [model list](https://docs.ollama.com/api/tags) and each model’s capabilities before using the [Ollama chat API](https://docs.ollama.com/api/chat) for analysis.

### Other servers and compatible APIs

For an alternate Ollama address or a compatible API, put **only the relevant line** in the Compose environment file. Replace the example address with your own. Skip this step for the built-in OpenAI and Gemini options.

```dotenv
DUET_LEDGER_OLLAMA_BASE_URL=http://192.168.1.20:11434/v1
DUET_LEDGER_RECEIPT_AI_BASE_URL=https://ai.example.com/v1
```

The Ollama address field accepts private hosts on port 11434. Set a different port in the server environment. A trailing `/v1` is removed for Ollama. Duet appends `/chat/completions` to the base URL for **OpenAI compatible**. The server must accept [Chat Completions image input](https://docs.ollama.com/api/openai-compatibility) and return text. HTTPS is required for compatible APIs using a key.

For development, edit `.env.dev` in the project directory and apply it to the development service with this command.

```sh
docker compose --env-file .env.dev -f compose.dev.yaml up -d --build --wait
```

For a regular installation, check the service’s `.env` and Compose `environment` entries, then recreate the container using the [operations guide](operations.md).

## First receipt

1. Enable **Settings → Receipt processing → Use receipt AI**. This defaults to off. Each analysis sends the photo to the selected provider.
2. Start with **Review before saving (recommended)**. Choose a default payment account for receipts independently of Quick entry. **Save receipt preferences** applies your choices across devices.
3. On the ledger page, select **Add receipt** next to Quick entry on desktop or use the camera button above **+** on mobile. Selecting a JPG or PNG starts analysis immediately. Use a clear photo up to 5 MB and 16 megapixels. Convert HEIC first.
4. Check the preview and fields. Use **Retake or replace photo** if needed. Add a time if desired and choose **Save transaction**. Photos kept in shared accounts are shared too.

**Payment time** uses the hours and minutes of the transaction or approval. If missing or unreadable, the field stays blank. Check that the time on a ticket is the purchase time, especially when departure or screening times are printed nearby.

**If only some fields were read**, fill in the missing details or select **Analyze again**. When fields are missing, existing entries are preserved. If all fields are filled in, confirm before replacing them. A retry sends the same photo again, may incur another charge and always requires review.

The image sent for analysis is limited to 1,100 pixels on the longer side, or 1,600 on retry. Small photos are never enlarged. This does not change the resolution of the attachment saved with the transaction.

**Quick entry** attaches photos without sending them for AI analysis.

**Discount example** · On December 20, 2026, you bought groceries at Hanbit Market. A 3,000 KRW coupon reduced the 32,000 KRW subtotal. You handed over 30,000 KRW and received 1,000 KRW in change. The expense is **29,000 KRW**.

| Field | Expected result |
| --- | --- |
| Description and date | Hanbit Market · 2026-12-20 |
| Amount and currency | 29,000 KRW |
| Category and account | Groceries · the cash account used |

Suggestions use built-in expense categories. Pick any custom category manually before saving. For refunds or cancellations, review the original transaction first and avoid automatic saving.

## Automatic saving

Select a mode in **Settings → Receipt processing**.

- **Review before saving** lets you check the expense first. You can disable category suggestions and duplicate checks.
- **Save automatically after analysis** records the expense in your default payment account. Categorization and duplicate checks remain on. Use **Edit** or **Undo** in the confirmation for 12 seconds. Undo moves the expense to trash.
- Turn off **Keep receipt photos** to analyze without attaching the image to the transaction.

Review is required when the default payment account is missing or unavailable in the current ledger, the currency differs, the date is in the future, the category cannot be matched or the result is uncertain. **Recognition errors are still possible.** Review refunds and cancellations manually.

With automatic saving, you can navigate or use Quick entry while the current tab processes one receipt at a time. The status appears at the bottom of the screen. If a review is needed or processing fails, open the notification after closing any other dialog. Keep the tab open and avoid refreshing until processing finishes.

Review is required for detected discounts or cancellations, the Other category, or when the model's transcription of the total line cannot confirm the amount. Zero and void payments leave the amount blank. Close the form without recording an expense if nothing was paid.

An identical photo or a matching merchant, date and amount in the same account pauses automatic saving. Check the existing record and close the form if it is a duplicate. New shots, other accounts and unsynced entries may escape detection. Attaching a photo via the [REST API](api.md) does not trigger analysis.

## Cost and privacy

- Analysis converts the photo to JPEG and sends it to the selected server. Providers may charge per request. Duplicate detection happens after the request.
- The provider and costs are shared across the server. Changing providers, changing the Ollama address or disabling AI resets personal receipt settings. Keys are encrypted and hidden after saving. Re-enter required keys when saving settings again. Reconfigure the connection after restoring a backup.
- Select **Manage → Receipt AI → Off → Save receipt AI settings** to delete the configuration and key and block new analyses. You can still attach photos. Requests already sent and separately running Ollama instances may continue.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| No Add receipt button | Check the server connection, your personal opt-in, an available writable account and **Settings → Page layout → Show Add receipt button**. Button visibility and mobile position apply per browser. |
| Settings fail to save | Check the provider, model ID and required key. For a compatible server, check its base URL and HTTPS. |
| Analysis fails | Verify image support, key permissions, quota and connectivity. Provider requests time out after 75 seconds. |
| Ollama is unreachable | Check connectivity from the container and match the full model name and tag in `ollama list`. |
| Busy or rate limited | The server handles one analysis at a time and up to ten requests per user per minute. Try again later. |
| Incorrect or unreadable amount | Retake the photo with the total and discounts in focus or enter the details manually. Reconnect before analyzing offline photos. |
| Transaction saved but attachment failed | Select **Retry photo changes** in the same form. Check the saved transaction before creating another. |
