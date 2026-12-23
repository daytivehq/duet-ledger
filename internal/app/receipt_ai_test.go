package app

import (
	"bytes"
	"encoding/json"
	"image"
	"image/png"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
)

const draftJSON = `{"title":"Market","date":"2026-12-20","amount":"1500","currency":"KRW","category":"food","total_line":"결제금액 1,500원","payment":"regular","discount":"none","certain":true}`

func TestReceiptAI(t *testing.T) {
	var calls atomic.Int32
	mock := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/api/show" {
			io.WriteString(w, `{"capabilities":["vision"]}`)
			return
		}
		calls.Add(1)
		b, _ := io.ReadAll(r.Body)
		if r.URL.Path != "/api/chat" || !bytes.Contains(b, []byte(`"images":["/9j/`)) || bytes.Contains(b, []byte("private.png")) {
			t.Error("unexpected image request")
		}
		json.NewEncoder(w).Encode(map[string]any{"message": map[string]string{"content": draftJSON}})
	}))
	defer mock.Close()
	t.Setenv("DUET_LEDGER_OLLAMA_BASE_URL", mock.URL+"/v1")
	a, _, c := newTestApp(t)
	account := c.account(c.personalLedger(), "개발", "bank", "KRW", "0")
	path := "/accounts/" + account + "/receipt-analysis"
	retry := false
	upload := func(c *testClient, path string, status int) receiptDraft {
		t.Helper()
		var b bytes.Buffer
		m := multipart.NewWriter(&b)
		f, _ := m.CreateFormFile("file", "private.png")
		png.Encode(f, image.NewRGBA(image.Rect(0, 0, 4, 4)))
		m.Close()
		req, _ := http.NewRequest("POST", c.server.URL+"/api"+path, &b)
		req.Header.Set("X-CSRF-Token", c.csrf)
		req.Header.Set("X-Receipt-Provider", "ollama")
		if retry {
			req.Header.Set("X-Receipt-Retry", "1")
		}
		req.Header.Set("Content-Type", m.FormDataContentType())
		res, err := c.http.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		body, _ := io.ReadAll(res.Body)
		if res.StatusCode != status {
			t.Fatalf("got %d %s", res.StatusCode, body)
		}
		var d receiptDraft
		json.Unmarshal(body, &d)
		return d
	}
	upload(c, path, 403)
	const settings = "/admin/receipt-ai"
	raw := c.send("PUT", settings, receiptAIConfig{Provider: "openai", Model: "vision", Key: "test-secret"}, 200, nil)
	var config string
	a.DB.QueryRow("SELECT value FROM server_settings WHERE key='receipt_ai'").Scan(&config)
	if config == "" || strings.Contains(config+string(raw), "test-secret") {
		t.Fatal("key exposure")
	}
	upload(c, path, 403)
	c.send("PUT", settings, receiptAIConfig{Provider: "ollama", Model: "vision"}, 200, nil)
	upload(c, path, 403)
	c.send("POST", settings+"/test", nil, 200, nil)
	prefs := receiptPreferences{Enabled: true, Automatic: true, Account: account, Categorize: true, Duplicates: true, KeepPhoto: true}
	c.send("PUT", "/me/receipt-preferences", prefs, 200, nil)
	var me User
	c.send("GET", "/me", nil, 200, &me)
	if me.ReceiptPreferences == nil || *me.ReceiptPreferences != prefs {
		t.Fatal(me.ReceiptPreferences)
	}
	inv, token := c.invite("account", account, "viewer")
	viewer := c.joinUser("reader", token)
	c.send("POST", "/invitations/"+inv+"/approve", map[string]any{}, 200, nil)
	viewer.send("POST", settings+"/ollama-models", map[string]string{}, 403, nil)
	viewer.send("POST", settings+"/test", nil, 403, nil)
	viewer.send("GET", "/me", nil, 200, &me)
	if me.ReceiptPreferences == nil || me.ReceiptPreferences.Enabled {
		t.Fatal("preferences leak")
	}
	viewer.send("PUT", settings, receiptAIConfig{}, 403, nil)
	upload(viewer, path, 403)
	d := upload(c, path, 200)
	if d.Title != "Market" || d.Duplicate || !d.Certain {
		t.Fatal(d)
	}
	retry = true
	if upload(c, path, 200).Certain {
		t.Fatal("automatic retry")
	}
	retry = false
	in := txInput(account, "expense", "1500")
	in.Title = "Market"
	in.Date = "2026-12-20"
	pid := c.create(in)
	if !upload(c, path, 200).Duplicate {
		t.Fatal("missing matching expense without photo")
	}
	var tx Transaction
	c.send("GET", "/transactions/"+pid, nil, 200, &tx)
	if tx.ID != pid || !tx.CanEdit {
		t.Fatal("cannot edit saved expense")
	}
	upload(c, "/transactions/"+pid+"/receipts", 201)
	if !upload(c, path, 200).Duplicate {
		t.Fatal("missing duplicate")
	}
	c.send("PUT", settings, receiptAIConfig{}, 200, nil)
	upload(c, path, 403)
	if calls.Load() != 5 {
		t.Fatal(calls.Load())
	}
}

func TestReceiptDraftValidation(t *testing.T) {
	for _, pair := range [][2]string{{"1500", "-1"}, {"1500", "0"}, {"1500", "1.01"}, {"12-20", "02-31"}, {"KRW", "XXX"}, {"food", "opening_balance"}, {"Market", ""}, {"regular", "discount"}, {"regular", "void"}, {"none", "10%"}, {"결제금액", "할인"}, {"1,500원", "1,000원"}, {"food", "other"}, {"1500", "{₩1,500원}"}} {
		d, err := parseReceiptDraft(strings.Replace(draftJSON, pair[0], pair[1], 1))
		if err != nil || d.Certain {
			t.Fatal(pair, d, err)
		}
		if pair[0] == "1500" && pair[1] != "{₩1,500원}" && d.Amount != "" {
			t.Fatal("invalid amount retained", d)
		}
	}
	for _, pair := range [][2]string{{`"1500"`, "1500"}, {`"1500"`, `""`}, {"1,500원", "0원"}, {"1,500원", "15 00원"}} {
		d, err := parseReceiptDraft(strings.Replace(draftJSON, pair[0], pair[1], 1))
		if err != nil || d.Title != "Market" || d.Certain {
			t.Fatal(pair, d, err)
		}
		if pair[1] == "1500" && d.Amount != "1500" || (pair[1] == "0원" || pair[1] == `""`) && d.Amount != "" {
			t.Fatal(pair, d)
		}
	}
	for _, raw := range []string{"{1500}", "₩1,500", "1,500 원", "{₩1,500원}"} {
		if receiptAmount(raw, "KRW") != "1500" {
			t.Fatal(raw)
		}
	}
	for _, raw := range []string{"1,50", "{120", "-500원", "1,500 2,000", "1.5", "(1200)", "000"} {
		if receiptAmount(raw, "KRW") != "" {
			t.Fatal(raw)
		}
	}
	if receiptAmount("1,500", "USD") != "" {
		t.Fatal("ambiguous decimal")
	}
	if !matchesReceiptTotal("Total: $12.50", "12.50", "USD") || matchesReceiptTotal("subtotal 12.50", "12.50", "USD") {
		t.Fatal("label")
	}
	for _, raw := range []string{"", "null", "{}", "not a receipt", `{"currency":"KRW","amount":"0"}`} {
		if _, err := parseReceiptDraft(raw); err == nil {
			t.Fatal(raw)
		}
	}
}

func TestReceiptPreviewSizeAndDigest(t *testing.T) {
	var b bytes.Buffer
	w := multipart.NewWriter(&b)
	f, _ := w.CreateFormFile("file", "test.png")
	if err := png.Encode(f, image.NewRGBA(image.Rect(0, 0, 1000, 2000))); err != nil {
		t.Fatal(err)
	}
	w.Close()
	var digest string
	for _, limit := range []int{0, 1100, 1600} {
		req := httptest.NewRequest("POST", "/", bytes.NewReader(b.Bytes()))
		req.Header.Set("Content-Type", w.FormDataContentType())
		img, err := prepareReceipt(req, limit)
		if err != nil {
			t.Fatal(err)
		}
		if digest == "" {
			digest = img.digest
		}
		cfg, _, err := image.DecodeConfig(bytes.NewReader(img.data))
		if limit == 0 {
			limit = 2000
		}
		if err != nil || img.digest != digest || cfg.Height != limit || cfg.Width != limit/2 {
			t.Fatal(cfg, err)
		}
	}
}

func TestReceiptPurchaseTime(t *testing.T) {
	for input, want := range map[string]string{
		"": "", "0:07": "00:07", "09:04:59": "09:04", "12:19": "12:19", "23:59:59": "23:59",
		"24:00": "", "12:60": "", "11:24:61": "", "12:35-14:51": "", "unknown": "",
	} {
		got, err := parseReceiptDraft(strings.Replace(draftJSON, `"date":`, `"time":"`+input+`","date":`, 1))
		if err != nil || got.Time != want || got.Amount != "1500" {
			t.Errorf("%q got time %q want %q err %v", input, got.Time, want, err)
		}
	}
}

func TestReceiptIgnoresScheduleTimes(t *testing.T) {
	for _, tc := range []struct{ category, label, want string }{
		{"transport", "출발", ""}, {"transport", "arrival", ""}, {"transport", "", ""}, {"other", "상영시간", ""}, {"transport", "승인시각", "13:07"}, {"food", "판매", "13:07"},
	} {
		raw := strings.Replace(draftJSON, "food", tc.category, 1)
		raw = strings.Replace(raw, `"date":`, `"time":"13:07:03","time_label":"`+tc.label+`","date":`, 1)
		d, err := parseReceiptDraft(raw)
		if err != nil || d.Time != tc.want {
			t.Fatal(tc, d, err)
		}
	}
}
