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

const draftJSON = `{"title":"Market","date":"2026-12-20","amount":"1500","currency":"KRW","category":"food","certain":true}`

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
	if calls.Load() != 4 {
		t.Fatal(calls.Load())
	}
}

func TestReceiptDraftValidation(t *testing.T) {
	for _, pair := range [][2]string{{"1500", "-1"}, {"1500", "0"}, {"1500", "1.01"}, {"12-20", "02-31"}, {"KRW", "XXX"}} {
		if _, err := parseReceiptDraft(strings.Replace(draftJSON, pair[0], pair[1], 1)); err == nil {
			t.Fatal(pair)
		}
	}
	if d, err := parseReceiptDraft(strings.Replace(draftJSON, "food", "opening_balance", 1)); err != nil || d.Certain || d.Category != "" {
		t.Fatal(d, err)
	}
}
