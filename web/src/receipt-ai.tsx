import { useState, useEffect } from "react";
import { isWritableAccount } from "./accounts";
import { api, post, type Account } from "./api";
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
      <a
        href={manualURL("receipt-ai")}
        target="_blank"
        rel="noopener noreferrer"
      >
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
  const [tested, setTested] = useState(false);
  const [configured, setConfigured] = useState(false);
  const [saved, setSaved] = useState(false);
  const task = useTask();
  useEffect(() => {
    let active = true;
    api<Settings>("/admin/receipt-ai", {}, true)
      .then((value) => {
        if (active) {
          setSettings(value);
          setConfigured(!!value.provider);
        }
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
            "연결 후 각 사용자가 설정 → 영수증 처리에서 사용을 켜야 해요. 제공자를 바꾸거나 끄면 개인별 영수증 설정이 초기화돼요.",
          )}
        </p>
        <ReceiptGuide />
        {settings && (
          <form
            onChange={() => {
              setSaved(false);
              setTested(false);
              setConfigured(false);
            }}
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
                setConfigured(!!next.provider);
                setTested(false);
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
              {configured && (
                <>
                  <button
                    type="button"
                    className="secondary-button"
                    onClick={() =>
                      task.run(async () => {
                        setTested(false);
                        setSaved(false);
                        await post("/admin/receipt-ai/test");
                        setTested(true);
                      })
                    }
                  >
                    {msg("연결 테스트")}
                  </button>
                  <small>
                    {msg(
                      "테스트용 이미지를 한 번 전송해요. 비용이 발생할 수 있어요.",
                    )}
                  </small>
                  {tested && (
                    <span role="status">
                      {msg("모델이 테스트 요청에 응답했어요.")}
                    </span>
                  )}
                </>
              )}
              {saved && <span role="status">{msg("설정을 저장했어요.")}</span>}
            </fieldset>
          </form>
        )}
        <ErrorText error={task.error} />
      </div>
    </section>
  );
}

export type ReceiptPreferences = {
  enabled: boolean;
  automatic: boolean;
  account: string;
  categorize: boolean;
  duplicates: boolean;
  keep_photo: boolean;
};

export function ReceiptSettings({
  provider,
  preferences,
  accounts,
  refresh,
  notify,
}: {
  provider: Provider;
  preferences: ReceiptPreferences;
  accounts: Account[];
  refresh: () => Promise<void>;
  notify: (text: string) => void;
}) {
  const [prefs, set] = useState(preferences);
  const task = useTask();
  const available = accounts.filter(isWritableAccount);
  const selected = available.find((a) => a.id === prefs.account);
  return (
    <section className="panel">
      <div className="setting-group">
        <h2 className="settings-section-title">{msg("영수증 처리")}</h2>
        <p className="settings-section-description">
          {msg(
            "영수증 등록에서 사진을 선택하면 {0}에 전송해요. 분석 비용이 발생할 수 있어요. 빠른 입력은 사진만 첨부해요.",
            [providers[provider]],
          )}
        </p>
        <ReceiptGuide />
        <form
          onSubmit={(e) => {
            e.preventDefault();
            void task.run(async () => {
              const next = await post<ReceiptPreferences>(
                "/me/receipt-preferences",
                { ...prefs, account: selected?.id || "" },
                "PUT",
              );
              set(next);
              await refresh();
              notify(msg("설정을 저장했어요."));
            });
          }}
        >
          <fieldset className="plain-fieldset" disabled={task.busy}>
            <label className="setting-row">
              <span>{msg("영수증 AI 사용")}</span>
              <input
                type="checkbox"
                checked={prefs.enabled}
                onChange={(e) => set({ ...prefs, enabled: e.target.checked })}
              />
            </label>
            {prefs.enabled && (
              <>
                <label className="form-label" htmlFor="receipt-method">
                  {msg("저장 방식")}
                </label>
                <select
                  className="field-select"
                  id="receipt-method"
                  value={prefs.automatic ? "save" : "review"}
                  onChange={(e) =>
                    set({
                      ...prefs,
                      automatic: e.target.value === "save",
                      ...(e.target.value === "save"
                        ? { duplicates: true, categorize: true }
                        : {}),
                    })
                  }
                >
                  <option value="review">
                    {msg("분석 후 확인하고 저장 (권장)")}
                  </option>
                  <option value="save">{msg("분석 후 자동 저장")}</option>
                </select>
                <label className="form-label" htmlFor="receipt-account">
                  {msg("영수증 기본 결제 계좌")}
                </label>
                <select
                  id="receipt-account"
                  className="field-select"
                  value={selected?.id || ""}
                  onChange={(e) => set({ ...prefs, account: e.target.value })}
                >
                  <option value="">{msg("등록할 때 확인")}</option>
                  {available.map((a) => (
                    <option key={a.id} value={a.id}>
                      {a.ledger_name} · {a.name} · {a.currency} ·{" "}
                      {a.shared ? msg("공유") : msg("개인")}
                    </option>
                  ))}
                </select>
                {prefs.automatic && (
                  <p className="inline-warning">
                    {msg(
                      "기본 결제 계좌에 바로 기록해요. 계좌를 사용할 수 없거나 중복·외화·불확실한 결과는 먼저 확인해요. 자동 저장 시 분류와 중복 확인은 항상 켜져요.",
                    )}
                  </p>
                )}
                {(
                  [
                    ["categorize", msg("카테고리 자동 분류")],
                    ["duplicates", msg("중복 영수증 확인")],
                    ["keep_photo", msg("영수증 사진 보관")],
                  ] as const
                ).map(([field, title]) => (
                  <label key={field} className="setting-row">
                    <span>{title}</span>
                    <input
                      type="checkbox"
                      checked={prefs[field]}
                      disabled={prefs.automatic && field !== "keep_photo"}
                      onChange={(e) =>
                        set({ ...prefs, [field]: e.target.checked })
                      }
                    />
                  </label>
                ))}
              </>
            )}
            <ErrorText error={task.error} />
            <button className="secondary-button settings-save">
              {msg("영수증 처리 설정 저장")}
            </button>
          </fieldset>
        </form>
      </div>
    </section>
  );
}

export function ReceiptPreview({
  photo,
  analyzing,
  notice,
  retake,
  busy,
  keep,
}: {
  photo: File;
  analyzing: boolean;
  notice: string;
  retake: (f: File) => void;
  busy: boolean;
  keep: boolean;
}) {
  const [src, setSrc] = useState("");
  useEffect(() => {
    const url = URL.createObjectURL(photo);
    setSrc(url);
    return () => URL.revokeObjectURL(url);
  }, [photo]);
  return (
    <div className="receipt-preview">
      {src && (
        <a href={src} target="_blank" rel="noopener noreferrer">
          <img alt={msg("영수증 미리보기")} src={src} />
        </a>
      )}
      <div>
        <label className="receipt-button">
          <span>{msg("다시 촬영 · 사진 변경")}</span>
          <input
            className="visually-hidden"
            type="file"
            accept="image/*"
            disabled={busy}
            onChange={(e) => {
              const f = e.target.files?.[0];
              if (f) retake(f);
              e.target.value = "";
            }}
          />
        </label>
        <small>
          {keep
            ? msg("사진도 함께 저장해요.")
            : msg("사진은 분석에만 사용해요.")}
        </small>
      </div>
      <div role="status">{analyzing ? msg("영수증 분석 중…") : notice}</div>
    </div>
  );
}
