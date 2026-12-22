import { useState, useEffect } from "react";
import { api, post } from "./api";
import { manualURL, msg } from "./i18n";
import { useTask } from "./use-task";
import { ErrorText } from "./ui";

export type ReceiptDraft = {
  title: string;
  amount: string;
  currency: string;
  date: string;
  category: string;
  certain: boolean;
  duplicate: boolean;
};

const providers = {
  openai: "OpenAI",
  gemini: "Gemini",
  ollama: "Ollama",
  custom: "OpenAI compatible",
};
export type Provider = keyof typeof providers;
type Settings = { provider: Provider | ""; model: string };

function ReceiptGuide() {
  return (
    <span className="api-help-links">
      <a href={manualURL("receipt-ai")} target="_blank" rel="noopener noreferrer">
        {msg("영수증 AI 설정과 활용")}
      </a>
    </span>
  );
}

export function ReceiptAISettings({
  refresh,
}: {
  refresh: () => Promise<void>;
}) {
  const [settings, setSettings] = useState<Settings>();
  const [key, setKey] = useState("");
  const [saved, setSaved] = useState(false);
  const task = useTask();
  useEffect(() => {
    let active = true;
    api<Settings>("/admin/receipt-ai", {}, true)
      .then((value) => {
        if (active) setSettings(value);
      })
      .catch((e) => {
        if (active) task.setError(e.message);
      });
    return () => {
      active = false;
    };
  }, []);
  return (
    <section className="panel">
      <div className="setting-group">
        <h2 className="settings-section-title">{msg("영수증 AI")}</h2>
        <p className="settings-section-description">
          {msg(
            "모든 사용자가 새 지출에서 사진을 분석할 수 있어요. 사진이 선택한 제공자에게 전송되며 비용이 발생할 수 있어요. 끄고 저장하면 연결 설정과 키가 삭제돼요.",
          )}
        </p>
        <ReceiptGuide />
        {settings && (
          <form
            onChange={() => setSaved(false)}
            onSubmit={(e) => {
              e.preventDefault();
              void task.run(async () => {
                const next = await post<Settings>(
                  "/admin/receipt-ai",
                  { ...settings, key },
                  "PUT",
                );
                setKey("");
                setSettings(next);
                await refresh();
                setSaved(true);
              });
            }}
          >
            <fieldset
              className="plain-fieldset receipt-ai"
              disabled={task.busy}
            >
              <label>
                {msg("AI 제공자")}
                <select
                  className="field-select"
                  value={settings.provider}
                  onChange={(e) => {
                    setSettings({
                      provider: e.target.value as Settings["provider"],
                      model: "",
                    });
                    setKey("");
                  }}
                >
                  <option value="">{msg("사용 안 함")}</option>
                  {Object.entries(providers).map(([id, name]) => (
                    <option key={id} value={id}>
                      {name}
                    </option>
                  ))}
                </select>
              </label>
              {settings.provider && (
                <>
                  <label>
                    {msg("이미지 분석 모델 ID")}
                    <input
                      className="field-input"
                      required
                      maxLength={150}
                      value={settings.model}
                      onChange={(e) =>
                        setSettings({ ...settings, model: e.target.value })
                      }
                    />
                  </label>
                  {settings.provider !== "ollama" && (
                    <label>
                      {msg("API 키 (저장할 때 다시 입력)")}
                      <input
                        className="field-input"
                        type="password"
                        autoComplete="new-password"
                        required={settings.provider !== "custom"}
                        value={key}
                        onChange={(e) => setKey(e.target.value)}
                      />
                    </label>
                  )}
                  {settings.provider === "ollama" && (
                    <small>
                      {msg(
                        "기본 주소는 http://host.docker.internal:11434/v1입니다. 서버에서 DUET_LEDGER_OLLAMA_BASE_URL로 변경할 수 있어요.",
                      )}
                    </small>
                  )}
                  {settings.provider === "custom" && (
                    <small>
                      {msg(
                        "서버에서 DUET_LEDGER_RECEIPT_AI_BASE_URL을 설정하세요. API 키 사용 시 HTTPS가 필요해요.",
                      )}
                    </small>
                  )}
                </>
              )}
              <button className="primary-button">
                {msg("영수증 AI 설정 저장")}
              </button>
              {saved && <span role="status">{msg("설정을 저장했어요.")}</span>}
            </fieldset>
          </form>
        )}
        <ErrorText error={task.error} />
      </div>
    </section>
  );
}

export function ReceiptAnalysis({
  provider,
  mode,
  change,
  analyze,
  notice,
  busy,
  hasFile,
  analyzing,
}: {
  provider: Provider;
  mode: string;
  change: (v: string) => void;
  analyze: () => void;
  notice: string;
  busy: boolean;
  hasFile: boolean;
  analyzing: boolean;
}) {
  return (
    <div className="receipt-ai">
      <label>
        {msg("영수증 AI")} · {providers[provider]}
        <select
          className="field-select"
          disabled={busy}
          value={mode}
          onChange={(e) => change(e.target.value)}
        >
          <option value="manual">{msg("버튼을 누를 때만 분석")}</option>
          <option value="review">{msg("사진 선택 시 분석 후 확인")}</option>
          <option value="save">{msg("사진 선택 시 분석 후 자동 저장")}</option>
        </select>
      </label>
      <small>
        {msg("분석 시 사진을 {0}에 보내요. 비용이 발생할 수 있어요.", [
          providers[provider],
        ])}
      </small>
      <ReceiptGuide />
      {mode === "save" && (
        <strong>
          {msg("선택한 계좌에 즉시 지출을 기록해요. 오인식에 주의하세요.")}
        </strong>
      )}
      {hasFile && (
        <button
          type="button"
          disabled={busy}
          className="secondary-button"
          onClick={analyze}
        >
          {analyzing ? msg("영수증 분석 중…") : msg("영수증 분석")}
        </button>
      )}
      {notice && (
        <div role="status" className="inline-warning">
          {notice}
        </div>
      )}
    </div>
  );
}
