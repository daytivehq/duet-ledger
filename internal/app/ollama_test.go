package app

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"slices"
	"testing"
)

func TestOllamaDiscovery(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/api/tags":
			io.WriteString(w, `{"models":[{"name":"text"},{"name":"qwen:9b"},{"name":"remote"},{"name":"qwen:4b"},{"name":"broken"}]}`)
		case "/api/show":
			var in struct{ Model string }
			json.NewDecoder(r.Body).Decode(&in)
			switch in.Model {
			case "broken":
				w.WriteHeader(500)
			case "text":
				io.WriteString(w, `{"capabilities":["embedding"]}`)
			case "remote":
				io.WriteString(w, `{"capabilities":["vision"],"remote_host":"https://example.com"}`)
			default:
				io.WriteString(w, `{"capabilities":["completion","vision"]}`)
			}
		default:
			t.Error(r.URL.Path)
		}
	}))
	defer server.Close()
	t.Setenv("DUET_LEDGER_OLLAMA_BASE_URL", server.URL+"/v1")
	_, _, c := newTestApp(t)
	var got struct {
		Models        []string
		Total, Failed int
	}
	const path = "/admin/receipt-ai"
	c.send("POST", path+"/ollama-models", map[string]string{"url": server.URL + "/v1/"}, 200, &got)
	if !slices.Equal(got.Models, []string{"qwen:4b", "qwen:9b"}) || got.Failed != 1 || got.Total != 5 {
		t.Fatal(got)
	}
	for _, model := range []string{"text", "remote", "broken", "x:cloud"} {
		c.send("PUT", path, receiptAIConfig{Provider: "ollama", Model: model}, 400, nil)
	}
	c.send("PUT", path, receiptAIConfig{Provider: "ollama", Model: "qwen:4b"}, 200, nil)
	var saved receiptAIConfig
	c.send("GET", path, nil, 200, &saved)
	if saved.OllamaURL != server.URL || saved.Model != "qwen:4b" {
		t.Fatal(saved)
	}
}
func TestOllamaAddress(t *testing.T) {
	t.Setenv("DUET_LEDGER_OLLAMA_BASE_URL", "")
	for _, invalid := range []string{"https://user:password@host:11434", "file:///etc/hosts", "http://host:123", "http://host:11434/api", "http://host:11434?key=1", socketURL} {
		if ollamaURL(invalid) != "" {
			t.Error(invalid)
		}
	}
	for _, base := range []string{"http://ollama:11434", "http://192.168.1.10:11434", ollamaDefault} {
		if ollamaURL(base+"/v1/") != base {
			t.Error(base)
		}
	}
	t.Setenv("DUET_LEDGER_OLLAMA_BASE_URL", socketURL)
	if ollamaURL("") != socketURL || ollamaURL("unix:///other.sock") != "" {
		t.Fatal("unexpected socket")
	}
}
