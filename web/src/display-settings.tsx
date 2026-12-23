import { useEffect, useState } from "react";
import { msg } from "./i18n";

export type DisplayPreferences = {
  showPageHeadings: boolean;
  receiptButton?: boolean;
  scopeTabs: "auto" | "always" | "never";
  mobileEntry: "bottom" | "top" | "both";
  floatingSide: "left" | "right";
};
const defaults: DisplayPreferences = {
  showPageHeadings: true,
  scopeTabs: "auto",
  mobileEntry: "bottom",
  floatingSide: "right",
};
const key = (id: string) => `duet-ledger-display-${id}`;
function load(id: string): DisplayPreferences {
  try {
    const value = JSON.parse(localStorage.getItem(key(id)) || "{}");
    return {
      showPageHeadings: value.showPageHeadings !== false,
      receiptButton: value.receiptButton,
      scopeTabs:
        value.scopeTabs === "always" || value.scopeTabs === "never"
          ? value.scopeTabs
          : "auto",
      mobileEntry:
        value.mobileEntry === "top" ||
        value.mobileEntry === "both" ||
        value.mobileEntry === "bottom"
          ? value.mobileEntry
          : value.mobileTopEntry === true
            ? value.mobileFloatingEntry === false
              ? "top"
              : "both"
            : "bottom",
      floatingSide: value.floatingSide === "left" ? "left" : "right",
    };
  } catch {
    return { ...defaults };
  }
}
export function useDisplayPreferences(id: string) {
  const [value, setValue] = useState(() => load(id));
  useEffect(() => {
    const sync = () => setValue(load(id));
    sync();
    window.addEventListener("duet-display", sync);
    window.addEventListener("storage", sync);
    return () => {
      window.removeEventListener("duet-display", sync);
      window.removeEventListener("storage", sync);
    };
  }, [id]);
  function save(next: DisplayPreferences) {
    localStorage.setItem(key(id), JSON.stringify(next));
    setValue(next);
    window.dispatchEvent(new Event("duet-display"));
  }
  return [value, save] as const;
}
export function useCompactLayout() {
  const [compact, setCompact] = useState(
    () => window.matchMedia?.("(max-width: 760px)").matches || false,
  );
  useEffect(() => {
    const media = window.matchMedia?.("(max-width: 760px)");
    if (!media) return;
    const change = () => setCompact(media.matches);
    media.addEventListener("change", change);
    return () => media.removeEventListener("change", change);
  }, []);
  return compact;
}
export function DisplaySettings({
  userId,
  receiptEnabled = false,
  embedded = false,
}: {
  userId: string;
  receiptEnabled?: boolean;
  embedded?: boolean;
}) {
  const [value, save] = useDisplayPreferences(userId);
  const [error, setError] = useState("");
  function update(next: DisplayPreferences) {
    try {
      save(next);
      setError("");
    } catch {
      setError(msg("이 브라우저에 설정을 저장하지 못했어요."));
    }
  }
  const Container = embedded ? "div" : "section";
  const Heading = embedded ? "h3" : "h2";
  return (
    <Container className={embedded ? "browser-settings-group" : "panel"}>
      <div className="setting-group">
        <Heading>{msg("화면 구성")}</Heading>
        {!embedded && (
          <p className="setting-explainer">
            {msg("이 계정의 현재 브라우저에 적용해요.")}
          </p>
        )}
        <label className="setting-row">
          <span>{msg("페이지 타이틀·설명 표시")}</span>
          <input
            type="checkbox"
            checked={value.showPageHeadings}
            onChange={(e) =>
              update({ ...value, showPageHeadings: e.target.checked })
            }
          />
        </label>
        <label className="setting-row">
          <span>{msg("조회 범위 버튼")}</span>
          <select
            className="field-select display-side"
            value={value.scopeTabs}
            onChange={(e) =>
              update({
                ...value,
                scopeTabs: e.target.value as DisplayPreferences["scopeTabs"],
              })
            }
          >
            <option value="auto">{msg("공유 시 자동 표시")}</option>
            <option value="always">{msg("항상 표시")}</option>
            <option value="never">{msg("항상 숨기기")}</option>
          </select>
        </label>
        <label className="setting-row">
          <span>{msg("모바일 빠른 입력 버튼 위치")}</span>
          <select
            className="field-select display-side"
            value={value.mobileEntry}
            onChange={(e) =>
              update({
                ...value,
                mobileEntry: e.target
                  .value as DisplayPreferences["mobileEntry"],
              })
            }
          >
            <option value="bottom">{msg("하단 버튼")}</option>
            <option value="top">{msg("상단 버튼")}</option>
            <option value="both">{msg("모두 표시")}</option>
          </select>
        </label>
        {receiptEnabled && (
          <label className="setting-row">
            <span>{msg("영수증 등록 버튼 표시")}</span>
            <input
              type="checkbox"
              checked={value.receiptButton !== false}
              onChange={(e) =>
                update({ ...value, receiptButton: e.target.checked })
              }
            />
          </label>
        )}
        {(value.mobileEntry !== "top" ||
          (receiptEnabled && value.receiptButton !== false)) && (
          <label className="setting-row">
            <span>
              {receiptEnabled
                ? msg("모바일 하단 버튼 위치")
                : msg("모바일 하단 + 버튼 위치")}
            </span>
            <select
              className="field-select display-side"
              value={value.floatingSide}
              onChange={(e) =>
                update({
                  ...value,
                  floatingSide: e.target.value as "left" | "right",
                })
              }
            >
              <option value="right">{msg("오른쪽")}</option>
              <option value="left">{msg("왼쪽")}</option>
            </select>
          </label>
        )}
        {error && (
          <p className="error-message" role="alert">
            {error}
          </p>
        )}
      </div>
    </Container>
  );
}
