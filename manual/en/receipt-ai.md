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
3. Save, open a new expense and analyze one photo. **Saving settings does not test the connection.** Check that the fields are populated.

See the [OpenAI model reference](https://developers.openai.com/api/docs/models/gpt-5.4-mini), [Gemini model reference](https://ai.google.dev/gemini-api/docs/models/gemini-3.6-flash) and [Gemini compatibility guide](https://ai.google.dev/gemini-api/docs/openai).

### Ollama

On the machine running Ollama, download an [example vision model](https://ollama.com/library/gemma3:4b) and check its name.

```sh
ollama pull gemma3:4b
ollama list
```

Choose **Ollama** and enter `gemma3:4b`. No key is needed. Duet defaults to `http://host.docker.internal:11434/v1`. A container may be unable to reach a loopback-only listener even on the same machine. Use a private address reachable from Duet and restrict access.

### Other servers and compatible APIs

For an alternate Ollama address or a compatible API, put **only the relevant line** in the Compose environment file. Replace the example address with your own. Skip this step for the built-in OpenAI and Gemini options.

```dotenv
DUET_LEDGER_OLLAMA_BASE_URL=http://192.168.1.20:11434/v1
DUET_LEDGER_RECEIPT_AI_BASE_URL=https://ai.example.com/v1
```

Duet appends `/chat/completions`. The server must accept [Chat Completions image input](https://docs.ollama.com/api/openai-compatibility) and return text. HTTPS is required for compatible APIs using a key.

For development, edit `.env.dev` in the project directory and apply it to the development service with this command.

```sh
docker compose --env-file .env.dev -f compose.dev.yaml up -d --build --wait
```

For a regular installation, check the service’s `.env` and Compose `environment` entries, then recreate the container using the [operations guide](operations.md).

## First receipt

1. Open **Quick entry → Expense** and choose the payment account. Start with a private test account and a photo without sensitive details.
2. Keep **Analyze only on request** selected. Choose one JPG or PNG up to 5 MB and 16 megapixels. Include the merchant, date and final payment. Convert HEIC first.
3. Select **Analyze receipt**. Confirm any replacement of existing input. Analysis clears the time, so enter it manually if needed.
4. Check the fields, make corrections and select **Save transaction**. Open the transaction to verify its photo and amount. Account sharing also shares the photo.

**Discount example** · On December 20, 2026, you bought groceries at Hanbit Market. A 3,000 KRW coupon reduced the 32,000 KRW subtotal. You handed over 30,000 KRW and received 1,000 KRW in change. The expense is **29,000 KRW**.

| Field | Expected result |
| --- | --- |
| Description and date | Hanbit Market · 2026-12-20 |
| Amount and currency | 29,000 KRW |
| Category and account | Groceries · the cash account used |

Suggestions use built-in expense categories. Pick any custom category manually before saving. For refunds or cancellations, review the original transaction first and avoid automatic saving.

## Automatic saving

Choose the mode **before selecting a photo**. Each new form starts in manual mode.

| Mode | What happens when you select a photo |
| --- | --- |
| Analyze only on request | The photo is attached. Select Analyze receipt to send it for analysis. |
| Analyze on selection and review | The fields are filled in. You decide when to save. |
| Analyze on selection and save automatically | Duet saves the expense and photo to the selected account when all checks pass. |

Automatic saving requires empty description, amount and note fields, a result marked certain, an available category, matching account currency and a date no later than today. For foreign currency, review the rate and converted amount. **Recognition errors are still possible.**

An identical photo already attached in the same account triggers a warning and pauses automatic saving. Check the existing record and close the form if it is a duplicate. New shots, edits, other accounts and unsynced entries can evade detection. Editing a transaction or attaching a photo via the [REST API](api.md) does not trigger analysis.

## Cost and privacy

- Analysis converts the photo to JPEG and sends it to the selected server. Providers may charge per request. Duplicate detection happens after the request.
- The connection and its costs are shared across the server. Keys are encrypted and hidden after saving. Re-enter required keys when saving settings again. Reconfigure the connection after restoring a backup.
- Select **Manage → Receipt AI → Off → Save receipt AI settings** to delete the configuration and key and block new analyses. You can still attach photos. Requests already sent and separately running Ollama instances may continue.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| No analysis controls | Ask an administrator to check settings, refresh and open a new expense in a writable account. |
| Settings fail to save | Check the provider, model ID and required key. For a compatible server, check its base URL and HTTPS. |
| Analysis fails | Verify image support, key permissions, quota and connectivity. Provider requests time out after 75 seconds. |
| Ollama is unreachable | Check connectivity from the container and match the full model name and tag in `ollama list`. |
| Busy or rate limited | The server handles one analysis at a time and up to ten requests per user per minute. Try again later. |
| Incorrect or unreadable amount | Retake the photo with the total and discounts in focus or enter the details manually. Reconnect before analyzing offline photos. |
| Transaction saved but attachment failed | Select **Retry photo changes** in the same form. Check the saved transaction before creating another. |
