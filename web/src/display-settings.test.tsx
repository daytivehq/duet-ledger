// @vitest-environment happy-dom
import { beforeEach, afterEach, it, expect, vi } from "vitest";
import {
  render,
  screen,
  cleanup,
  waitFor,
  fireEvent,
} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { Application } from "./app";
import { Auth } from "./auth";
import { DisplaySettings } from "./display-settings";
import { AppearanceSettings } from "./appearance";
import { Modal } from "./ui";
import { lockPageScroll } from "./scroll-lock";
import { api, post, type User } from "./api";

vi.mock("./api", async (original) => ({
  ...(await original<typeof import("./api")>()),
  api: vi.fn(),
  post: vi.fn(),
}));
const user: User = {
  id: "display-user",
  name: "사용자",
  username: "tester",
  locale: "ko",
  timezone: "Asia/Seoul",
  admin: false,
  csrf: "csrf",
  totp_enabled: false,
};
let compact = false;
beforeEach(() => {
  localStorage.clear();
  history.replaceState({}, "", "/home");
  vi.stubGlobal(
    "matchMedia",
    vi.fn((query: string) => ({
      matches: query === "(max-width: 760px)" && compact,
      media: query,
      addEventListener: vi.fn(),
      removeEventListener: vi.fn(),
    })),
  );
  vi.mocked(api).mockReset();
  vi.mocked(post).mockReset();
  vi.mocked(api).mockImplementation(async (path) => {
    if (path === "/accounts" || path === "/ledgers") return [] as any;
    if (path === "/appearance")
      return {
        css: { name: "", revision: "" },
        font: { name: "", revision: "" },
      } as any;
    return {
      items: [],
      count: 0,
      page: 1,
      page_size: 50,
      totals: [],
      categories: [],
      daily: [],
    } as any;
  });
  vi.mocked(post).mockResolvedValue(user);
});
afterEach(() => {
  cleanup();
  compact = false;
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  localStorage.clear();
});
const appProps = () => ({
  user,
  setUser: vi.fn(),
  invite: "",
  clearInvite: vi.fn(),
  joined: false,
});

it("defaults to 100% while preserving an explicitly saved scale", () => {
  const view = render(<AppearanceSettings userId={user.id} />);
  expect((screen.getByLabelText("글씨 크기") as HTMLInputElement).value).toBe(
    "100",
  );
  view.unmount();
  localStorage.setItem(
    `duet-ledger-appearance-${user.id}`,
    JSON.stringify({ scale: 117 }),
  );
  render(<AppearanceSettings userId={user.id} />);
  expect((screen.getByLabelText("글씨 크기") as HTMLInputElement).value).toBe(
    "117",
  );
});
it("saves browser-specific layout choices and updates the mobile screen immediately", async () => {
  compact = true;
  const actor = userEvent.setup();
  render(
    <>
      <Application {...appProps()} />
      <DisplaySettings userId={user.id} />
    </>,
  );
  await waitFor(() =>
    expect(
      document.querySelector(".period-toolbar .header-right"),
    ).not.toBeNull(),
  );
  expect(document.querySelector("header.app-header")).toBeNull();
  expect(document.querySelectorAll(".user-menu-wrap")).toHaveLength(1);
  await actor.click(screen.getByLabelText("페이지 타이틀·설명 표시"));
  expect(
    document
      .querySelector(".page-heading")
      ?.classList.contains("heading-collapsed"),
  ).toBe(true);
  const position = screen.getByLabelText("모바일 빠른 입력 버튼 위치");
  expect(document.querySelector(".app-footer")).toBeNull();
  expect(document.querySelector(".scope-tabs")).toBeNull();
  expect(document.querySelector(".heading-actions button")).toBeNull();
  await actor.selectOptions(position, "both");
  expect(document.querySelector(".heading-actions button")).not.toBeNull();
  expect(document.querySelector(".mobile-fab")).not.toBeNull();
  await actor.selectOptions(position, "bottom");
  expect(document.querySelector(".heading-actions button")).toBeNull();
  await actor.selectOptions(
    screen.getByLabelText("모바일 하단 + 버튼 위치"),
    "left",
  );
  expect(document.querySelector(".mobile-fab-left")).not.toBeNull();
  await actor.selectOptions(position, "top");
  expect(document.querySelector(".mobile-fab")).toBeNull();
  expect(
    JSON.parse(localStorage.getItem(`duet-ledger-display-${user.id}`)!),
  ).toEqual({
    showPageHeadings: false,
    scopeTabs: "auto",
    mobileEntry: "top",
    floatingSide: "left",
  });
});
it("keeps one account menu beside month navigation on mobile ledger pages", async () => {
  compact = true;
  history.replaceState({}, "", "/ledger");
  render(<Application {...appProps()} />);
  await waitFor(() =>
    expect(
      document.querySelector(".period-toolbar .header-right"),
    ).not.toBeNull(),
  );
  expect(document.querySelector(".period-toolbar .month-nav")).not.toBeNull();
  expect(document.querySelectorAll(".user-menu-wrap")).toHaveLength(1);
  expect(document.querySelector(".mobile-logo")).toBeNull();
});
it("sends the 30-day choice with login credentials", async () => {
  const actor = userEvent.setup();
  render(<Auth initialized={true} invite="" onLogin={vi.fn()} />);
  await actor.type(screen.getByLabelText("아이디"), "tester");
  await actor.type(
    screen.getByLabelText("비밀번호", { exact: true }),
    "password-123",
  );
  await actor.click(screen.getByLabelText("30일 동안 로그인 유지"));
  await actor.click(screen.getByRole("button", { name: "로그인" }));
  await waitFor(() =>
    expect(post).toHaveBeenCalledWith(
      "/login",
      expect.objectContaining({ remember: true, username: "tester" }),
    ),
  );
});
it("locks the page until every nested dialog closes and restores original styles and scroll", () => {
  vi.stubGlobal("scrollY", 240);
  vi.stubGlobal("scrollX", 0);
  const scroll = vi.fn();
  vi.stubGlobal("scrollTo", scroll);
  document.body.style.position = "relative";
  const outer = lockPageScroll(),
    inner = lockPageScroll();
  expect(document.body.style.position).toBe("fixed");
  expect(document.body.style.top).toBe("-240px");
  outer();
  outer();
  expect(document.body.style.position).toBe("fixed");
  inner();
  expect(document.body.style.position).toBe("relative");
  expect(document.body.style.top).toBe("");
  expect(scroll).toHaveBeenCalledWith(0, 240);
  document.body.style.removeProperty("position");
});
it("releases the scroll lock when a modal unmounts", () => {
  const view = render(
    <Modal title="Dialog" onClose={vi.fn()}>
      Content
    </Modal>,
  );
  expect(document.body.style.position).toBe("fixed");
  view.unmount();
  expect(document.body.style.position).toBe("");
});

it("uses a page header for long dialogs while retaining compact month selection", async () => {
  const close = vi.fn();
  const view = render(
    <Modal title="Long form" onClose={close}>
      Form
    </Modal>,
  );
  expect(screen.getByRole("dialog").classList.contains("page-dialog")).toBe(
    true,
  );
  fireEvent(
    screen.getByRole("dialog"),
    new Event("cancel", { cancelable: true }),
  );
  expect(close).toHaveBeenCalledOnce();
  view.unmount();
  render(
    <Modal title="Month" compact onClose={close}>
      Choices
    </Modal>,
  );
  expect(screen.getByRole("dialog").classList.contains("compact-dialog")).toBe(
    true,
  );
  expect(screen.queryByRole("button", { name: "뒤로가기" })).toBeNull();
});

it("keeps account creation beside the ledger and profile controls when mobile titles are hidden", async () => {
  compact = true;
  history.replaceState({}, "", "/accounts");
  localStorage.setItem(
    `duet-ledger-display-${user.id}`,
    JSON.stringify({ showPageHeadings: false }),
  );
  const actor = userEvent.setup();
  render(<Application {...appProps()} />);
  const create = document.querySelector<HTMLButtonElement>(
    ".mobile-account-create",
  )!;
  expect(create.closest(".period-toolbar")).not.toBeNull();
  expect(
    document.querySelector(".period-toolbar .header-right"),
  ).not.toBeNull();
  expect(document.querySelector(".scope-controls-row .scope-tabs")).toBeNull();
  await actor.click(create);
  expect(await screen.findByRole("dialog")).toBeTruthy();
});
it("identifies trash in the breadcrumb and headings without the old banner", async () => {
  const actor = userEvent.setup();
  render(<Application {...appProps()} />);
  await actor.click(screen.getByRole("button", { name: "사용자 메뉴" }));
  await actor.click(screen.getByRole("button", { name: "설정" }));
  const row = screen
    .getByText("기록 휴지통", { exact: true })
    .closest(".setting-row")!;
  await actor.click(row.querySelector(".secondary-button")!);
  expect(screen.getByRole("heading", { level: 1 }).textContent).toBe(
    "삭제한 기록을 살펴봐요.",
  );
  expect(
    document.querySelector(".desktop-breadcrumb strong")?.textContent,
  ).toBe("휴지통");
  expect(document.querySelector(".trash-mode")).toBeNull();
  expect(
    screen.queryByRole("button", { name: "일반 내역으로 돌아가기" }),
  ).toBeNull();
  await actor.click(screen.getAllByRole("button", { name: "가계부" })[0]);
  expect(screen.getByRole("heading", { level: 1 }).textContent).toBe(
    "하루하루, 차곡차곡.",
  );
});

it("places mobile account creation in the page heading when titles are visible", async () => {
  compact = true;
  history.replaceState({}, "", "/accounts");
  render(<Application {...appProps()} />);
  expect(document.querySelector(".heading-actions button")?.textContent).toBe(
    "계좌 만들기",
  );
  expect(document.querySelector(".mobile-account-create")).toBeNull();
});

it.each(["home", "ledger", "stats", "accounts"])(
  "keeps the desktop action beside the date controls without scope tabs on %s",
  async (page) => {
    history.replaceState({}, "", `/${page}`);
    const actor = userEvent.setup();
    render(<Application {...appProps()} />);
    const button = document.querySelector<HTMLButtonElement>(
      ".period-toolbar > .primary-button",
    )!;
    expect(button).not.toBeNull();
    expect(document.querySelector(".heading-actions button")).toBeNull();
    expect(button.textContent).toBe(
      page === "accounts" ? "계좌 만들기" : "빠른 입력",
    );
    await actor.click(button);
    expect(await screen.findByRole("dialog")).toBeTruthy();
  },
);

it.each([
  [false, false, true, false],
  [true, false, true, false],
  [false, true, true, false],
  [true, true, false, false],
  [true, true, true, true],
])(
  "영수증 등록 표시 조건 (서버 %s, 사용자 %s, 표시 %s)",
  async (server, enabled, show, expected) => {
    const props = appProps();
    const client = {
      ...user,
      receipt_ai: server ? ("ollama" as const) : undefined,
      receipt_preferences: {
        enabled,
        automatic: false,
        account: "",
        duplicates: true,
        categorize: true,
        keep_photo: true,
      },
    };
    const fallback = vi.mocked(api).getMockImplementation()!;
    vi.mocked(api).mockImplementation(async (path, options) => {
      if (path === "/accounts")
        return [
          {
            id: "pay",
            name: "카드",
            kind: "bank",
            balance: "0",
            currency: "KRW",
            scale: 0,
            role: "owner",
            archived: false,
          },
        ] as any;
      if (path === "/me") return client as any;
      return fallback(path, options);
    });
    localStorage.setItem(
      "duet-ledger-display-" + user.id,
      JSON.stringify({ receiptButton: show }),
    );
    render(<Application {...props} user={client} />);
    await waitFor(() => expect(props.setUser).toHaveBeenCalled());
    expect(!!screen.queryByRole("button", { name: "영수증 등록" })).toBe(
      expected,
    );
  },
);

it.each(["save", "review", "error"])(
  "자동 저장은 다른 입력을 막지 않고 처리한다 (%s)",
  async (mode) => {
    const actor = userEvent.setup();
    const client = {
      ...user,
      receipt_ai: "ollama" as const,
      receipt_preferences: {
        enabled: true,
        automatic: true,
        account: "pay",
        duplicates: true,
        categorize: true,
        keep_photo: false,
      },
    };
    const fallback = vi.mocked(api).getMockImplementation()!;
    let finish!: () => void;
    const pending = new Promise<void>((resolve) => {
      finish = resolve;
    });
    vi.mocked(api).mockImplementation(async (path, options) => {
      if (path === "/accounts")
        return [
          {
            id: "pay",
            name: "카드",
            kind: "bank",
            balance: "0",
            currency: "KRW",
            scale: 0,
            role: "owner",
            archived: false,
          },
        ] as any;
      if (path === "/me") return client as any;
      if (path.startsWith("/categories"))
        return [
          { code: "food", kind: "expense", name: "식비", hidden: false },
        ] as any;
      if (path.endsWith("/receipt-analysis")) {
        await pending;
        if (mode === "error") throw new Error("연결 실패");
        return {
          date: "2025-01-02",
          time: "12:19",
          currency: "KRW",
          amount: "1500",
          title: "Market",
          category: "food",
          certain: mode === "save",
        } as any;
      }
      return fallback(path, options);
    });
    vi.mocked(post).mockResolvedValue({ id: "tx" });
    render(<Application {...appProps()} user={client} />);
    await screen.findByRole("button", { name: "영수증 등록" });
    const input = document.querySelector<HTMLInputElement>(
      "input[type=file][hidden]",
    )!;
    await actor.upload(
      input,
      new File(["sample"], "test.jpg", { type: "image/jpeg" }),
    );
    await screen.findByText("영수증 분석 중…");
    expect(screen.queryByRole("dialog")).toBeNull();
    await actor.click(screen.getAllByRole("button", { name: "빠른 입력" })[0]);
    await screen.findByRole("dialog");
    finish();
    await waitFor(() =>
      expect(
        vi
          .mocked(api)
          .mock.calls.some(([path]) => path.endsWith("/receipt-analysis")),
      ).toBe(true),
    );
    if (mode === "save")
      await waitFor(() =>
        expect(post).toHaveBeenCalledWith(
          "/transactions",
          expect.objectContaining({ time: "12:19", amount: "1500" }),
          "POST",
          expect.anything(),
        ),
      );
    expect(screen.getByRole("dialog")).toBeTruthy();
    await actor.click(screen.getByRole("button", { name: "뒤로가기" }));
    if (mode === "save") {
      await screen.findByText(/저장 완료/);
    } else {
      await actor.click(
        await screen.findByRole("button", { name: "영수증 확인" }),
      );
      if (mode === "review") await screen.findByDisplayValue("12:19");
      else await screen.findByText("연결 실패");
      expect(post).not.toHaveBeenCalled();
    }
    expect(
      vi
        .mocked(api)
        .mock.calls.filter(([path]) => path.endsWith("/receipt-analysis")),
    ).toHaveLength(1);
  },
);

it.each(["ledger", "account"])(
  "shows scopes for a shared %s and clears hidden filters",
  async (kind) => {
    const fallback = vi.mocked(api).getMockImplementation()!;
    vi.mocked(api).mockImplementation(async (path, options) => {
      if (kind === "ledger" && path === "/ledgers")
        return [{ id: "l", kind: "shared", name: "family" }] as any;
      if (kind === "account" && path === "/accounts")
        return [
          {
            id: "a",
            shared: true,
            name: "bank",
            balance: "0",
            currency: "KRW",
            scale: 0,
            role: "owner",
          },
        ] as any;
      return fallback(path, options);
    });
    const actor = userEvent.setup();
    render(
      <>
        <Application {...appProps()} />
        <DisplaySettings userId={user.id} />
      </>,
    );
    await actor.click(await screen.findByRole("button", { name: "공유" }));
    expect(
      document.querySelector(".scope-controls-row > .primary-button"),
    ).not.toBeNull();
    const choice = screen.getByLabelText("조회 범위 버튼");
    await actor.selectOptions(choice, "never");
    expect(document.querySelector(".scope-tabs")).toBeNull();
    await actor.selectOptions(choice, "always");
    expect(
      screen
        .getByRole("button", { name: "모아 보기" })
        .getAttribute("aria-pressed"),
    ).toBe("true");
  },
);
it.each([
  [true, false, "top"],
  [true, true, "both"],
  [false, true, "bottom"],
  [false, false, "bottom"],
])(
  "migrates old mobile preferences %s and %s",
  (mobileTopEntry, mobileFloatingEntry, expected) => {
    localStorage.setItem(
      "duet-ledger-display-" + user.id,
      JSON.stringify({ mobileTopEntry, mobileFloatingEntry }),
    );
    render(<DisplaySettings userId={user.id} />);
    expect(
      (screen.getByLabelText("모바일 빠른 입력 버튼 위치") as HTMLSelectElement)
        .value,
    ).toBe(expected);
  },
);
