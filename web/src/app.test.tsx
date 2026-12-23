// @vitest-environment happy-dom
import { dateRange } from "./dates";
import { afterEach, beforeEach, describe, it, expect, vi } from "vitest";
import {
  cleanup,
  render,
  screen,
  waitFor,
  fireEvent,
} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { AccountTrashDialog } from "./preferences";
import { Auth } from "./auth";
import { EntryDialog, AccountDialog, DetailDialog } from "./dialogs";
import {
  APIError,
  post,
  api,
  toMinor,
  formatMoney,
  type Account,
  type User,
  type Ledger,
  type Transaction,
} from "./api";

vi.mock("./api", async (importOriginal) => {
  const original = await importOriginal<typeof import("./api")>();
  return { ...original, api: vi.fn(), post: vi.fn() };
});
const user: User = {
  id: "u1",
  username: "minsu",
  name: "민수",
  admin: true,
  locale: "ko",
  timezone: "Asia/Seoul",
  totp_enabled: false,
  csrf: "test-csrf",
};
const ledger: Ledger = {
  id: "l1",
  name: "개인",
  kind: "personal",
  role: "owner",
  timezone: "Asia/Seoul",
};
const account: Account = {
  id: "a1",
  ledger_id: "l1",
  ledger_name: "개인",
  name: "내 통장",
  kind: "bank",
  currency: "USD",
  scale: 2,
  opening: "10000",
  balance: "10000",
  archived: false,
  version: 1,
  role: "owner",
  shared: false,
  owner_name: "민수",
};
const props = () => ({
  user,
  ledgers: [ledger],
  accounts: [account],
  refresh: vi.fn(async () => {}),
  close: vi.fn(),
  notify: vi.fn(),
});
beforeEach(() => {
  vi.mocked(post).mockReset();
  vi.mocked(api).mockReset();
  vi.mocked(api).mockImplementation(async (path) =>
    path.startsWith("/categories")
      ? ((path.includes("kind=income")
          ? [{ code: "salary", name: "월급", kind: "income", hidden: false }]
          : [
              { code: "food", name: "식비", kind: "expense", hidden: false },
            ]) as any)
      : ({} as any),
  );
});
afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

describe("정확한 금액과 기간", () => {
  it("소수와 큰 금액을 부동소수점 오차 없이 처리한다", () => {
    expect(toMinor("12.34", 2)).toBe("1234");
    expect(toMinor("0.01", 2)).toBe("1");
    expect(toMinor("-1.50", 2)).toBe("-150");
    expect(formatMoney("9000000000000000", 0, "KRW")).toBe(
      "9,000,000,000,000,000원",
    );
    expect(() => toMinor("1.234", 2)).toThrow();
    expect(() => toMinor("1.2", 0)).toThrow();
  });
  it("월말·윤년·월요일 시작 주간을 정확히 선택한다", () => {
    expect(dateRange("2024-02-15", "month")).toEqual([
      "2024-02-01",
      "2024-02-29",
    ]);
    expect(dateRange("2026-10-22", "week")).toEqual([
      "2026-10-19",
      "2026-10-25",
    ]);
    expect(dateRange("2026-10-22", "year")).toEqual([
      "2026-01-01",
      "2026-12-31",
    ]);
  });
});
describe("실제 입력 화면", () => {
  it("초기 코드 없이 첫 관리자 계정을 만든다", async () => {
    const actor = userEvent.setup();
    const onLogin = vi.fn();
    vi.mocked(post).mockResolvedValue(user);
    render(<Auth initialized={false} invite="" onLogin={onLogin} />);
    expect(screen.queryByLabelText("초기 설정 코드")).toBeNull();
    expect(screen.getByText(/처음 만든 계정이 관리자가 됩니다/)).toBeTruthy();
    await actor.type(screen.getByLabelText("표시할 이름"), "민수");
    await actor.type(screen.getByLabelText("아이디"), "minsu");
    await actor.type(
      screen.getByLabelText("비밀번호 · 8자 이상"),
      "my-first-private-password",
    );
    await actor.type(
      screen.getByLabelText("비밀번호 다시 입력"),
      "my-first-private-password",
    );
    await actor.click(
      screen.getByRole("button", { name: "내 가계부 시작하기" }),
    );
    await waitFor(() => expect(onLogin).toHaveBeenCalledWith(user, false));
    expect(post).toHaveBeenCalledWith("/setup", {
      username: "minsu",
      name: "민수",
      password: "my-first-private-password",
    });
  });
  it("다른 사람이 초기 설정을 마치면 로그인 화면으로 바꾼다", async () => {
    const actor = userEvent.setup();
    vi.mocked(post).mockRejectedValue(
      new APIError(409, "conflict", "이미 초기 설정을 마쳤어요."),
    );
    render(<Auth initialized={false} invite="" onLogin={vi.fn()} />);
    await actor.type(screen.getByLabelText("표시할 이름"), "민수");
    await actor.type(screen.getByLabelText("아이디"), "minsu");
    await actor.type(
      screen.getByLabelText("비밀번호 · 8자 이상"),
      "my-first-private-password",
    );
    await actor.type(
      screen.getByLabelText("비밀번호 다시 입력"),
      "my-first-private-password",
    );
    await actor.click(
      screen.getByRole("button", { name: "내 가계부 시작하기" }),
    );
    expect(await screen.findByRole("button", { name: "로그인" })).toBeTruthy();
    expect(screen.queryByLabelText("표시할 이름")).toBeNull();
    expect(
      screen.getByText(
        "이미 관리자 계정이 만들어졌어요. 기존 계정으로 로그인해 주세요.",
      ),
    ).toBeTruthy();
  });
  it("로그인 정보를 API로 전달하고 인증 코드 요청에 대응한다", async () => {
    const actor = userEvent.setup();
    const onLogin = vi.fn();
    vi.mocked(post)
      .mockRejectedValueOnce(new APIError(401, "totp_required", "코드 필요"))
      .mockResolvedValueOnce(user);
    render(<Auth initialized invite="" onLogin={onLogin} />);
    await actor.type(screen.getByLabelText("아이디"), "minsu");
    await actor.type(
      screen.getByLabelText("비밀번호"),
      "correct-password-for-login",
    );
    await actor.click(screen.getByRole("button", { name: "로그인" }));
    expect(
      await screen.findByLabelText("인증 앱 코드 또는 복구 코드"),
    ).toBeTruthy();
    await actor.type(
      screen.getByLabelText("인증 앱 코드 또는 복구 코드"),
      "123456",
    );
    await actor.click(screen.getByRole("button", { name: "로그인" }));
    await waitFor(() => expect(onLogin).toHaveBeenCalledWith(user, false));
    expect(vi.mocked(post).mock.calls[1][1]).toMatchObject({
      username: "minsu",
      code: "123456",
    });
  });
  it("개인 계좌의 지출을 최소 단위 문자열로 저장한다", async () => {
    const actor = userEvent.setup();
    const p = props();
    vi.mocked(post).mockResolvedValue({ id: "posting1" });
    render(<EntryDialog {...p} />);
    expect(screen.getByText("나에게만 보이는 기록이에요.")).toBeTruthy();
    await actor.type(screen.getByLabelText("금액"), "12.34");
    await actor.type(screen.getByLabelText("내용"), "점심 식사");
    await actor.click(screen.getByRole("button", { name: "기록 저장하기" }));
    await waitFor(() => expect(p.close).toHaveBeenCalled());
    expect(post).toHaveBeenCalledWith(
      "/transactions",
      expect.objectContaining({
        amount: "1234",
        account_id: "a1",
        kind: "expense",
      }),
      "POST",
      expect.objectContaining({ "Idempotency-Key": expect.any(String) }),
    );
  });
  it("공유 계좌는 저장 전에 공개 대상을 알린다", () => {
    const p = props();
    p.accounts = [{ ...account, shared: true }];
    render(<EntryDialog {...p} />);
    expect(screen.getByText("공유된 계좌에 기록하고 있어요.")).toBeTruthy();
    expect(
      screen.getByText("거래 내용과 첨부 사진도 공유 대상에게 보입니다."),
    ).toBeTruthy();
  });
  it("대상 계좌를 바꾸지 않고 음수 부채 잔액으로 계좌를 만든다", async () => {
    const actor = userEvent.setup();
    const p = props();
    vi.mocked(post).mockResolvedValue({ id: "newaccount" });
    render(<AccountDialog {...p} entry={() => {}} showLedger={() => {}} />);
    await actor.type(screen.getByLabelText("계좌 이름"), "신용카드");
    await actor.selectOptions(screen.getByLabelText("계좌 종류"), "card");
    await actor.clear(screen.getByLabelText("시작 잔액"));
    await actor.type(screen.getByLabelText("시작 잔액"), "-50000");
    await actor.click(screen.getByRole("button", { name: "계좌 만들기" }));
    await waitFor(() => expect(p.close).toHaveBeenCalled());
    expect(post).toHaveBeenCalledWith(
      "/accounts",
      expect.objectContaining({
        opening: "-50000",
        kind: "card",
        ledger_id: "l1",
        currency: "KRW",
      }),
    );
  });
  it("사진 실패 뒤 재시도해도 거래를 중복 생성하지 않는다", async () => {
    const actor = userEvent.setup();
    const p = props();
    vi.mocked(post).mockResolvedValue({ id: "saved" });
    let uploads = 0;
    vi.mocked(api).mockImplementation(async (path) => {
      if (path.startsWith("/categories"))
        return [
          { code: "food", name: "식비", kind: "expense", hidden: false },
        ] as any;
      if (uploads++ === 0) throw new Error("사진 전송 실패");
      return { id: "receipt" } as any;
    });
    render(<EntryDialog {...p} />);
    await actor.type(screen.getByLabelText("금액"), "12.34");
    await actor.type(screen.getByLabelText("내용"), "영수증 기록");
    const input = document.querySelector(
      "input[type=file]",
    ) as HTMLInputElement;
    await actor.upload(
      input,
      new File(["test"], "receipt.png", { type: "image/png" }),
    );
    await actor.click(screen.getByRole("button", { name: "기록 저장하기" }));
    expect(await screen.findByText("사진 전송 실패")).toBeTruthy();
    await actor.click(
      screen.getByRole("button", { name: "사진 변경 다시 시도" }),
    );
    await waitFor(() => expect(p.close).toHaveBeenCalled());
    expect(post).toHaveBeenCalledTimes(1);
    expect(
      vi.mocked(api).mock.calls.filter(([path]) => path.endsWith("/receipts")),
    ).toHaveLength(2);
  });
});

describe("계좌·기록 휴지통과 저장 단축키", () => {
  it("Ctrl+Enter는 저장하며 입력 중 조합·반복 키는 무시한다", async () => {
    const actor = userEvent.setup();
    const p = props();
    vi.mocked(post).mockResolvedValue({ id: "saved" });
    render(<EntryDialog {...p} />);
    await actor.type(screen.getByLabelText("금액"), "12.34");
    await actor.type(screen.getByLabelText("내용"), "Lunch");
    const input = screen.getByLabelText("내용");
    fireEvent.keyDown(input, {
      key: "Enter",
      ctrlKey: true,
      isComposing: true,
    });
    fireEvent.keyDown(input, { key: "Enter", ctrlKey: true, repeat: true });
    expect(post).not.toHaveBeenCalled();
    await actor.click(input);
    await actor.keyboard("{Control>}{Enter}{/Control}");
    await waitFor(() => expect(p.close).toHaveBeenCalledOnce());
    expect(post).toHaveBeenCalledTimes(1);
    expect(post).toHaveBeenCalledWith(
      "/transactions",
      expect.objectContaining({ amount: "1234", title: "Lunch" }),
      "POST",
      expect.anything(),
    );
  });
  it("계좌 상세의 API ID는 접혀 있으며 조회 사용자도 펼쳐 복사한다", async () => {
    const actor = userEvent.setup();
    const writeText = vi
      .spyOn(navigator.clipboard, "writeText")
      .mockResolvedValue();
    const p = props();
    render(
      <AccountDialog
        {...p}
        account={{ ...account, role: "viewer" }}
        entry={vi.fn()}
        showLedger={vi.fn()}
      />,
    );
    const summary = screen.getByText("API 계좌 ID");
    expect(summary.closest("details")?.open).toBe(false);
    expect(screen.queryByRole("button", { name: /계좌 설정/ })).toBeNull();
    await actor.click(summary);
    expect(summary.closest("details")?.open).toBe(true);
    expect((screen.getByLabelText("계좌 ID") as HTMLInputElement).value).toBe(
      account.id,
    );
    await actor.click(screen.getByRole("button", { name: "복사" }));
    await waitFor(() =>
      expect(p.notify).toHaveBeenCalledWith("계좌 ID를 복사했어요."),
    );
    expect(writeText).toHaveBeenCalledWith(account.id);
    expect(post).not.toHaveBeenCalled();
  });
  it("계좌 삭제는 이름 입력 없이 확인·취소하고 기록 유지 설명을 보여준다", async () => {
    const actor = userEvent.setup();
    const p = props();
    const confirm = vi.fn(() => false);
    vi.stubGlobal("confirm", confirm);
    const prompt = vi.fn();
    vi.stubGlobal("prompt", prompt);
    vi.mocked(post).mockResolvedValue({ ok: true });
    render(
      <AccountDialog
        {...p}
        account={account}
        entry={vi.fn()}
        showLedger={vi.fn()}
      />,
    );
    await actor.click(screen.getByRole("button", { name: /계좌 설정/ }));
    expect(screen.getByLabelText("계좌 보관")).toBeTruthy();
    expect(screen.getByText(/보관·삭제해도 기존 기록은 유지/)).toBeTruthy();
    await actor.click(screen.getByRole("button", { name: "계좌 삭제" }));
    expect(post).not.toHaveBeenCalled();
    confirm.mockReturnValue(true);
    await actor.click(screen.getByRole("button", { name: "계좌 삭제" }));
    await waitFor(() => expect(p.close).toHaveBeenCalled());
    expect(prompt).not.toHaveBeenCalled();
    expect(post).toHaveBeenCalledWith(
      "/accounts/a1",
      { confirm: true, version: 1 },
      "DELETE",
    );
  });
  it("기록 영구 삭제는 경고 확인 후 최신 버전을 보내고 취소하면 유지한다", async () => {
    const actor = userEvent.setup();
    const p = props();
    const confirm = vi.fn(() => false);
    vi.stubGlobal("confirm", confirm);
    vi.mocked(post).mockResolvedValue({ deleted: 1, cleanup_pending: 0 });
    const transaction: Transaction = {
      id: "p1",
      kind: "expense",
      date: "2026-10-21",
      time: "12:00",
      timezone: "UTC",
      currency: "USD",
      scale: 2,
      version: 2,
      creator: "민수",
      creator_username: "minsu",
      can_edit: true,
      can_purge: true,
      deleted: true,
      legs: [
        {
          id: "p1",
          account_id: "a1",
          amount: "-100",
          title: "Lunch",
          category: "food",
          note: "",
          receipts: [],
        },
      ],
    };
    render(<DetailDialog {...p} transaction={transaction} edit={vi.fn()} />);
    await actor.click(screen.getByRole("button", { name: "영구 삭제" }));
    expect(post).not.toHaveBeenCalled();
    expect(confirm).toHaveBeenCalledWith(
      expect.stringContaining("복구할 수 없어요"),
    );
    confirm.mockReturnValue(true);
    await actor.click(screen.getByRole("button", { name: "영구 삭제" }));
    await waitFor(() => expect(p.close).toHaveBeenCalled());
    expect(post).toHaveBeenCalledWith(
      "/transactions/p1/permanent",
      { confirm: true, version: 2 },
      "DELETE",
    );
  });
  it("계좌 휴지통 비우기는 화면에 표시한 계좌만 확인 후 삭제한다", async () => {
    const actor = userEvent.setup();
    const p = props();
    vi.stubGlobal(
      "confirm",
      vi.fn(() => true),
    );
    vi.mocked(api)
      .mockResolvedValueOnce([
        { id: "a1", name: "Deleted", ledger_name: "Private" },
      ])
      .mockResolvedValueOnce([]);
    vi.mocked(post).mockResolvedValue({ deleted: 1, cleanup_pending: 0 });
    render(<AccountTrashDialog {...p} />);
    await actor.click(
      await screen.findByRole("button", { name: "계좌 휴지통 비우기" }),
    );
    await waitFor(() =>
      expect(screen.getByText("삭제한 계좌가 없어요.")).toBeTruthy(),
    );
    expect(post).toHaveBeenCalledWith(
      "/accounts/trash",
      { confirm: true, ids: ["a1"] },
      "DELETE",
    );
    expect(p.refresh).toHaveBeenCalledOnce();
  });
});

describe("영수증 AI", () => {
  const photo = new File(["receipt"], "sample.png", { type: "image/png" });
  function setup(
    duplicate = false,
    certain = true,
    automatic = false,
    keep_photo = true,
    payment = "a1",
    draft: Record<string, unknown> = {},
  ) {
    const p = props();
    vi.mocked(post).mockResolvedValue({ id: "expense" });
    vi.mocked(api).mockImplementation(async (path) => {
      if (path.startsWith("/categories"))
        return [
          { code: "food", name: "식비", kind: "expense", hidden: false },
        ] as any;
      if (path.endsWith("/receipt-analysis"))
        return {
          title: "Market",
          amount: "42.50",
          date: "2025-01-01",
          time: "12:19",
          category: "food",
          currency: "USD",
          certain,
          duplicate,
          ...draft,
        } as any;
      return {} as any;
    });
    render(
      <EntryDialog
        {...p}
        receipt={photo}
        user={{
          ...user,
          receipt_ai: "ollama",
          receipt_preferences: {
            enabled: true,
            automatic,
            account: payment,
            categorize: true,
            duplicates: true,
            keep_photo,
          },
        }}
      />,
    );
    return p;
  }
  it("빠른 입력에 사진을 첨부해도 분석하지 않는다", async () => {
    render(
      <EntryDialog
        {...props()}
        user={{
          ...user,
          receipt_ai: "ollama",
          receipt_preferences: {
            enabled: true,
            automatic: true,
            account: "a1",
            categorize: true,
            duplicates: true,
            keep_photo: true,
          },
        }}
      />,
    );
    await userEvent
      .setup()
      .upload(screen.getByLabelText("영수증 사진 선택"), photo);
    expect(screen.queryByText("영수증 AI")).toBeNull();
    expect(
      vi
        .mocked(api)
        .mock.calls.some(([path]) => path.endsWith("receipt-analysis")),
    ).toBe(false);
  });
  it("부분 인식 후 다시 분석하면 기존 값을 유지하며 자동 저장하지 않는다", async () => {
    const actor = userEvent.setup();
    setup(false, true, true, true, "a1", {
      amount: "",
      currency: "",
      date: "",
    });
    await screen.findByText(/직접 입력할 항목/);
    expect(screen.getByDisplayValue("Market")).toBeTruthy();
    expect(post).not.toHaveBeenCalled();
    vi.mocked(api).mockResolvedValueOnce({
      title: "Other",
      amount: "42.50",
      date: "2025-01-01",
      category: "food",
      currency: "USD",
      certain: true,
    });
    await actor.click(screen.getByRole("button", { name: "다시 분석" }));
    await screen.findByDisplayValue("42.50");
    expect(screen.getByDisplayValue("Market")).toBeTruthy();
    expect(screen.getByDisplayValue("2025-01-01")).toBeTruthy();
    expect(api).toHaveBeenCalledWith(
      "/accounts/a1/receipt-analysis",
      expect.objectContaining({
        headers: expect.objectContaining({ "X-Receipt-Retry": "1" }),
      }),
    );
    expect(post).not.toHaveBeenCalled();
  });
  it("금액 검토가 필요하면 자동 저장을 멈춘다", async () => {
    setup(false, true, true, true, "a1", { review: true });
    await screen.findByText(/최종 결제 금액/);
    expect(post).not.toHaveBeenCalled();
  });
  it("등록은 즉시 분석하고 기본은 검토 후 저장한다", async () => {
    setup();
    expect(await screen.findByDisplayValue("Market")).toBeTruthy();
    expect(screen.getByDisplayValue("42.50")).toBeTruthy();
    expect(screen.getByAltText("영수증 미리보기")).toBeTruthy();
    expect(screen.getByDisplayValue("12:19")).toBeTruthy();
    expect(post).not.toHaveBeenCalled();
  });
  it("기본 결제 계좌가 없으면 확인하고 사진 보관 해제 시 첨부하지 않는다", async () => {
    setup(false, true, true, false, "");
    await screen.findByDisplayValue("Market");
    expect(post).not.toHaveBeenCalled();
    await userEvent
      .setup()
      .click(screen.getByRole("button", { name: "기록 저장하기" }));
    expect(post).toHaveBeenCalledTimes(1);
    expect(
      vi.mocked(api).mock.calls.some(([path]) => path.endsWith("/receipts")),
    ).toBe(false);
  });
  it.each([
    [true, true],
    [false, false],
    [false, true],
  ])(
    "중복 %s 확실 %s 조건으로 자동 저장을 결정한다",
    async (duplicate, certain) => {
      const p = setup(duplicate, certain, true);
      if (duplicate || !certain) {
        await screen.findByText(
          duplicate ? /같은 사진 또는/ : /분석 결과와 계좌/,
        );
        expect(post).not.toHaveBeenCalled();
      } else {
        await waitFor(() => expect(p.close).toHaveBeenCalled());
        expect(post).toHaveBeenCalledTimes(1);
        expect(post).toHaveBeenCalledWith(
          "/transactions",
          expect.objectContaining({
            amount: "4250",
            time: "12:19",
            account_id: "a1",
            title: "Market",
          }),
          "POST",
          expect.anything(),
        );
        expect(api).toHaveBeenCalledWith(
          "/transactions/expense/receipts",
          expect.objectContaining({ body: expect.any(FormData) }),
        );
      }
    },
  );
});
