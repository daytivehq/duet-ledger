package app

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"slices"
	"strings"
	"syscall"
	"time"
)

const ollamaSocket = "/run/duet-ollama/ollama.sock"
const socketURL = "unix://" + ollamaSocket
const ollamaDefault = "http://host.docker.internal:11434"

func defaultOllamaURL() string {
	base := strings.TrimSpace(os.Getenv("DUET_LEDGER_OLLAMA_BASE_URL"))
	if base == "" {
		return ollamaDefault
	}
	return strings.TrimSuffix(strings.TrimRight(base, "/"), "/v1")
}

// Only the operator can authorize an alternate port, URL prefix, or socket.
// Resolve host names again at dial time and connect only to a checked IP.
func ollamaURL(raw string) string {
	base := strings.TrimSuffix(strings.TrimRight(strings.TrimSpace(raw), "/"), "/v1")
	if raw == "" {
		base = defaultOllamaURL()
	}
	if base == socketURL && base == defaultOllamaURL() {
		return base
	}
	u, err := url.Parse(base)
	if err != nil || len(base) > 512 || u.Hostname() == "" || u.User != nil || u.RawQuery != "" || u.ForceQuery || strings.ContainsAny(base, "#%") || (u.Scheme != "http" && u.Scheme != "https") {
		return ""
	}
	if base != defaultOllamaURL() && (u.Path != "" || u.Port() != "11434") {
		return ""
	}
	return base
}

func ollamaClient(base string) *http.Client {
	transport := &http.Transport{DisableKeepAlives: true}
	dialer := net.Dialer{Timeout: 5 * time.Second}
	transport.DialContext = func(ctx context.Context, network, addr string) (net.Conn, error) {
		if base == socketURL {
			return dialer.DialContext(ctx, "unix", ollamaSocket)
		}
		if base == defaultOllamaURL() {
			return dialer.DialContext(ctx, network, addr)
		}
		host, port, err := net.SplitHostPort(addr)
		if err != nil {
			return nil, err
		}
		ips, err := net.DefaultResolver.LookupNetIP(ctx, "ip", host)
		if err != nil {
			return nil, err
		}
		for _, ip := range ips {
			ip = ip.Unmap()
			if ip.IsPrivate() || ip.IsLoopback() {
				return dialer.DialContext(ctx, network, net.JoinHostPort(ip.String(), port))
			}
		}
		return nil, errOllamaAddress
	}
	return &http.Client{Transport: transport, Timeout: 75 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
}

func ollamaOrigin(base string) string {
	if base == socketURL {
		return "http://localhost:11434"
	}
	return base
}

var errOllamaAddress = bad("Ollama 내부 주소와 11434 포트를 확인해 주세요. 다른 포트는 서버 환경 변수로 지정하세요.")

func ollamaError(err error, status int) error {
	var dns *net.DNSError
	var ne net.Error
	switch {
	case errors.Is(err, errOllamaAddress):
		return errOllamaAddress
	case errors.As(err, &dns):
		return bad("Ollama 주소를 찾지 못했어요. 호스트 이름과 Docker 네트워크를 확인하세요.")
	case errors.Is(err, syscall.ENOENT) || errors.Is(err, syscall.EACCES):
		return bad("Ollama 소켓이 없거나 접근할 수 없어요. 소켓 서비스와 폴더 연결을 확인하세요.")
	case errors.Is(err, syscall.ECONNREFUSED):
		return bad("Ollama가 연결을 거부했어요. 실행 상태와 수신 주소를 확인하세요.")
	case errors.As(err, &ne) && ne.Timeout():
		return bad("Ollama 응답 시간이 초과됐어요. 네트워크와 모델 실행 상태를 확인하세요.")
	case status == 401 || status == 403:
		return bad("Ollama 접근이 거부됐어요. 서버의 접근 정책을 확인하세요.")
	case status == 404:
		return bad("Ollama API 또는 모델을 찾지 못했어요. 서버 주소와 설치한 모델을 확인하세요.")
	case status >= 500:
		return bad("Ollama 서버에서 처리하지 못했어요. 메모리와 서버 로그를 확인하세요.")
	default:
		return bad("Ollama 응답을 확인하지 못했어요. 서버 주소, 연결 상태와 API 지원 여부를 확인하세요.")
	}
}

func ollamaMetadata(ctx context.Context, base, model string, result any) error {
	method, path := http.MethodGet, "/api/tags"
	var body io.Reader
	if model != "" {
		method, path = http.MethodPost, "/api/show"
		payload, _ := json.Marshal(map[string]string{"model": model})
		body = bytes.NewReader(payload)
	}
	req, err := http.NewRequestWithContext(ctx, method, ollamaOrigin(base)+path, body)
	if err != nil {
		return errOllamaAddress
	}
	req.Header.Set("Content-Type", "application/json")
	res, err := ollamaClient(base).Do(req)
	if err != nil {
		return ollamaError(err, 0)
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		return ollamaError(nil, res.StatusCode)
	}
	if err := json.NewDecoder(io.LimitReader(res.Body, 2<<20)).Decode(result); err != nil {
		return ollamaError(err, 0)
	}
	return nil
}

func visionModel(ctx context.Context, base, model string) (bool, error) {
	var info struct {
		Capabilities []string `json:"capabilities"`
		RemoteHost   string   `json:"remote_host"`
		RemoteModel  string   `json:"remote_model"`
	}
	if !validName(model, 150) || strings.HasSuffix(model, ":cloud") || strings.HasSuffix(model, "-cloud") {
		return false, nil
	}
	if err := ollamaMetadata(ctx, base, model, &info); err != nil {
		return false, err
	}
	return info.RemoteHost == "" && info.RemoteModel == "" && slices.Contains(info.Capabilities, "vision"), nil
}

func (a *App) ollamaModels(w http.ResponseWriter, r *http.Request, u *User) error {
	if !u.Admin {
		return forbidden()
	}
	var input struct {
		URL string `json:"url"`
	}
	if err := decode(r, &input); err != nil {
		return err
	}
	base := ollamaURL(input.URL)
	if base == "" {
		return errOllamaAddress
	}
	if !a.apiRate("ollama-models:"+u.ID, 20) {
		return &apiError{429, "rate_limit", "잠시 후 다시 시도해 주세요."}
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	var tags struct {
		Models []struct {
			Name string `json:"name"`
		} `json:"models"`
	}
	if err := ollamaMetadata(ctx, base, "", &tags); err != nil {
		return err
	}
	if tags.Models == nil {
		return ollamaError(nil, 0)
	}
	models := []string{}
	failed := 0
	for _, m := range tags.Models {
		ok, err := visionModel(ctx, base, m.Name)
		if ctx.Err() != nil {
			return ollamaError(ctx.Err(), 0)
		}
		if err != nil {
			failed++
			continue
		}
		if ok {
			models = append(models, m.Name)
		}
	}
	if failed > 0 && len(models) == 0 {
		return ollamaError(nil, 0)
	}
	slices.Sort(models)
	writeJSON(w, 200, map[string]any{"models": models, "total": len(tags.Models), "failed": failed})
	return nil
}

// Keep amounts as decimal strings so currency validation never uses floats.
var receiptSchema = json.RawMessage(`{"type":"object","required":["title","date","time_label","time","currency","total_line","discount","amount","category","payment","certain"],"properties":{"title":{"type":"string"},"date":{"type":"string"},"time_label":{"type":"string"},"time":{"type":"string"},"currency":{"type":"string"},"total_line":{"type":"string"},"discount":{"type":"string"},"amount":{"type":"string"},"category":{"type":"string"},"payment":{"type":"string","enum":["regular","discount","void","unclear"]},"certain":{"type":"boolean"}}}`)

func (c receiptAIConfig) ollamaChat(ctx context.Context, encoded, prompt string) (string, error) {
	base := ollamaURL(c.OllamaURL)
	if base == "" {
		return "", errOllamaAddress
	}
	payload := map[string]any{"model": c.Model, "stream": false, "think": false, "messages": []any{map[string]any{"role": "user", "content": prompt, "images": []string{encoded}}}}
	if prompt == receiptPrompt || prompt == retryPrompt {
		payload["format"] = receiptSchema
		payload["options"] = map[string]int{"temperature": 0}
	}
	raw, err := json.Marshal(payload)
	if err != nil {
		return "", err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.endpoint(), bytes.NewReader(raw))
	if err != nil {
		return "", errOllamaAddress
	}
	req.Header.Set("Content-Type", "application/json")
	res, err := ollamaClient(base).Do(req)
	if err != nil {
		return "", ollamaError(err, 0)
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		return "", ollamaError(nil, res.StatusCode)
	}
	var out struct{ Message struct{ Content string } }
	if err = json.NewDecoder(io.LimitReader(res.Body, 1<<20)).Decode(&out); err != nil || strings.TrimSpace(out.Message.Content) == "" {
		return "", ollamaError(err, 0)
	}
	return out.Message.Content, nil
}
