import { ReceiptImage } from "./receipt-photo";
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
  time: string;
  category: string;
  certain: boolean;
  duplicate: boolean;
  review: boolean;
};

const providers = {
  openai: "OpenAI",
  gemini: "Gemini",
  ollama: "Ollama",
  custom: "OpenAI compatible",
};
export type Provider = keyof typeof providers;
type Settings = {
  provider: Provider | "";
  model: string;
  ollama_url: string;
  ollama_default: string;
};
type ModelList = { models: string[]; total: number; failed: number };
function OllamaSettings({
  settings,
  change,
}: {
  settings: Settings;
  change: (value: Settings) => void;
}) {
  const [lookup, setLookup] = useState<string | null>(settings.ollama_url);
  const [revision, reload] = useState(0);
  const [list, setList] = useState<ModelList>();
  const [error, setError] = useState("");
  useEffect(() => {
    if (lookup === null) return;
    let active = true;
    setList(undefined);
    setError("");
    post<ModelList>("/admin/receipt-ai/ollama-models", { url: lookup })
      .then((data) => {
        if (active) setList(data);
      })
      .catch((e) => {
        if (active) setError(e.message);
      });
    return () => {
      active = false;
    };
  }, [lookup, revision]);
  function address(url: string) {
    setList(undefined);
    setError("");
    setLookup(null);
    change({ ...settings, ollama_url: url, model: "" });
  }
  const loading = lookup !== null && !list && !error;
  const selected = list?.models.includes(settings.model);
  return (
    <>
      <label>
        {msg("Ollama 서버 주소")}
        <input
          className="field-input"
          required
          value={settings.ollama_url}
          placeholder="http://ollama:11434"
          onChange={(e) => address(e.target.value)}
        />
      </label>
      <small>
        {settings.ollama_url.startsWith("unix:")
          ? msg("이 PC에 설치된 Ollama에 전용 소켓으로 연결해요.")
          : msg(
              "듀엣 서버에서 접근할 수 있는 내부 주소를 입력하세요. 주소를 바꿔 저장하면 개인별 영수증 설정이 초기화돼요.",
            )}
      </small>
      <div className="ollama-actions">
        <button
          type="button"
          className="secondary-button"
          disabled={loading || !settings.ollama_url.trim()}
          onClick={() => {
            setLookup(settings.ollama_url);
            reload((x) => x + 1);
          }}
        >
          {loading ? msg("모델 확인 중…") : msg("모델 새로고침")}
        </button>
        {settings.ollama_default &&
          settings.ollama_url !== settings.ollama_default && (
            <button
              className="text-link"
              type="button"
              onClick={() => {
                address(settings.ollama_default);
                setLookup(settings.ollama_default);
              }}
            >
              {msg("기본 주소로 복원")}
            </button>
          )}
      </div>
      <ErrorText error={error} />
      {list && (
        <small role="status">
          {list.models.length
            ? msg("연결됨 · 전체 {0}개 중 이미지 분석 가능 {1}개", [
                list.total,
                list.models.length,
              ])
            : msg(
                "연결됐지만 이미지 입력을 지원하는 로컬 모델이 없어요. 모델을 설치한 뒤 새로고침하세요.",
              )}
        </small>
      )}
      {!!list?.failed && (
        <small>{msg("일부 모델의 정보를 확인하지 못했어요.")}</small>
      )}
      {list && settings.model && !selected && (
        <small>{msg("저장한 모델을 사용할 수 없어요. 다시 선택하세요.")}</small>
      )}
      <label>
        {msg("이미지 분석 모델 ID")}
        <select
          className="field-select"
          required
          value={selected ? settings.model : ""}
          onChange={(e) => change({ ...settings, model: e.target.value })}
        >
          <option value="" disabled>
            {msg("이미지 분석 모델 선택")}
          </option>
          {list?.models.map((name) => (
            <option key={name} value={name}>
              {name}
            </option>
          ))}
        </select>
      </label>
    </>
  );
}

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
                  {
                    provider: settings.provider,
                    model: settings.model,
                    ollama_url:
                      settings.provider === "ollama" ? settings.ollama_url : "",
                    key,
                  },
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
                      ollama_url: settings.ollama_default,
                      ollama_default: settings.ollama_default,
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
                  {settings.provider === "ollama" ? (
                    <OllamaSettings
                      settings={settings}
                      change={(value) => {
                        setSettings(value);
                        setConfigured(false);
                        setSaved(false);
                        setTested(false);
                        task.setError("");
                      }}
                    />
                  ) : (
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
                  )}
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
                      "창을 띄우지 않고 분석해요. 완료될 때까지 이 탭을 열어 두세요. 기본 계좌가 없거나 중복·외화·불확실한 결과는 알림에서 확인하세요. 자동 분류와 중복 확인은 항상 켜져요.",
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
  openPhoto,
  analyzing,
  notice,
  retake,
  retry,
  busy,
  keep,
}: {
  photo: File;
  openPhoto?: (src: string) => void;
  analyzing: boolean;
  notice: string;
  retake: (f: File) => void;
  retry: () => void;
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
        <ReceiptImage
          src={src}
          alt={msg("영수증 미리보기")}
          openPhoto={openPhoto}
        />
      )}
      <div>
        <button
          className="receipt-button"
          type="button"
          disabled={busy}
          onClick={retry}
        >
          {msg("다시 분석")}
        </button>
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
