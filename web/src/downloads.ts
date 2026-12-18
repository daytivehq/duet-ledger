import { msg } from "./i18n";

const chunkSize = 48 * 1024;
type FileBridge = Pick<MessagePort, "postMessage" | "onmessage">;
const bridge = (window as Window & { DuetLedgerFiles?: FileBridge }).DuetLedgerFiles;
let requestId = 0;
const replies = new Map<number, (ok: boolean) => void>();
let queue = Promise.resolve();

export const androidApp = Boolean(bridge);

if (bridge) {
  bridge.onmessage = ({ data }) => {
    const reply = JSON.parse(data) as { id: number; ok: boolean };
    replies.get(reply.id)?.(reply.ok);
  };
}

function exportError() {
  return new Error(msg("내보내기에 실패했어요."));
}

export function openAndroidSettings() {
  bridge?.postMessage(JSON.stringify({ action: "settings" }));
}

function sendDownloadMessage(
  channel: FileBridge,
  action: "begin" | "chunk" | "end" | "cancel",
  details: { name?: string; mime?: string; data?: string } = {},
) {
  const id = ++requestId;
  return new Promise<void>((resolve, reject) => {
    const complete = (ok: boolean) => {
      clearTimeout(timer);
      replies.delete(id);
      if (ok) resolve();
      else reject(exportError());
    };
    const timer = setTimeout(() => complete(false), 30_000);
    replies.set(id, complete);
    try {
      channel.postMessage(JSON.stringify({ action, id, ...details }));
    } catch {
      complete(false);
    }
  });
}

async function transfer(stream: ReadableStream<Uint8Array>, name: string, mime: string) {
  if (!bridge) throw exportError();
  const channel = bridge;
  const reader = stream.getReader();
  try {
    await sendDownloadMessage(channel, "begin", { name, mime });
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      for (let offset = 0; offset < value.length; offset += chunkSize) {
        const chunk = value.subarray(offset, offset + chunkSize);
        const data = btoa(String.fromCharCode(...chunk));
        await sendDownloadMessage(channel, "chunk", { data });
      }
    }
    await sendDownloadMessage(channel, "end");
  } catch (error) {
    void reader.cancel().catch(() => {});
    // Messages are delivered in order, so the next export can start after this cancellation.
    void sendDownloadMessage(channel, "cancel").catch(() => {});
    throw error;
  } finally {
    reader.releaseLock();
  }
}

function saveInApp(stream: ReadableStream<Uint8Array>, name: string, mime: string) {
  const saved = queue.then(() => transfer(stream, name, mime));
  queue = saved.catch(() => {});
  return saved;
}

export function saveBlob(blob: Blob, name: string): Promise<void> {
  if (androidApp) return saveInApp(blob.stream(), name, blob.type);
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  return Promise.resolve();
}

export async function saveResponse(response: Response, name: string) {
  if (androidApp && response.body) {
    await saveInApp(response.body, name, response.headers.get("Content-Type")?.split(";")[0] || "");
  } else {
    await saveBlob(await response.blob(), name);
  }
}
