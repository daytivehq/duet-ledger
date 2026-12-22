// @vitest-environment happy-dom
import { afterEach, expect, it, vi } from "vitest";
import { cleanup, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { api, post } from "./api";
import { ReceiptAISettings } from "./receipt-ai";

vi.mock("./api", async (original) => ({
  ...(await original<typeof import("./api")>()),
  api: vi.fn(),
  post: vi.fn(),
}));
afterEach(() => {
  cleanup();
  vi.resetAllMocks();
});
const url = "http://ollama:11434";
const initial = {
  provider: "",
  model: "",
  ollama_url: url,
  ollama_default: url,
};

it("discovers vision models and invalidates a selection after changing hosts", async () => {
  vi.mocked(api).mockResolvedValue(initial);
  vi.mocked(post)
    .mockResolvedValueOnce({ models: ["qwen3.5:4b"], total: 2, failed: 0 })
    .mockResolvedValueOnce({ models: [], total: 0, failed: 0 });
  const actor = userEvent.setup();
  render(<ReceiptAISettings refresh={vi.fn()} />);
  await actor.selectOptions(
    await screen.findByLabelText("AI 제공자"),
    "ollama",
  );
  expect(
    await screen.findByText("연결됨 · 전체 2개 중 이미지 분석 가능 1개"),
  ).toBeTruthy();
  const model = screen.getByLabelText(
    "이미지 분석 모델 ID",
  ) as HTMLSelectElement;
  await actor.selectOptions(model, "qwen3.5:4b");
  await actor.clear(screen.getByLabelText("Ollama 서버 주소"));
  expect(model.value).toBe("");
  expect(screen.queryByText("qwen3.5:4b")).toBeNull();
  await actor.click(screen.getByText("기본 주소로 복원"));
  expect(await screen.findByText(/로컬 모델이 없어요/)).toBeTruthy();
});

it("saves the selected model and address without sending server defaults", async () => {
  vi.mocked(api).mockResolvedValue(initial);
  vi.mocked(post)
    .mockResolvedValueOnce({ models: ["vision"], total: 1, failed: 0 })
    .mockResolvedValueOnce({ ...initial, provider: "ollama", model: "vision" });
  const actor = userEvent.setup();
  const refresh = vi.fn(async () => {});
  render(<ReceiptAISettings refresh={refresh} />);
  await actor.selectOptions(
    await screen.findByLabelText("AI 제공자"),
    "ollama",
  );
  await actor.selectOptions(
    await screen.findByLabelText("이미지 분석 모델 ID"),
    "vision",
  );
  await actor.click(screen.getByText("영수증 AI 설정 저장"));
  await waitFor(() => expect(refresh).toHaveBeenCalledOnce());
  expect(post).toHaveBeenLastCalledWith(
    "/admin/receipt-ai",
    { provider: "ollama", key: "", model: "vision", ollama_url: url },
    "PUT",
  );
});
