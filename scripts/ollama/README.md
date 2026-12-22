# Fedora 네이티브 Ollama와 듀엣 개발용 Docker 연결

Ollama가 같은 PC의 `127.0.0.1:11434`에서 실행되는 환경용입니다. 사용자 systemd가 전용 폴더의 Unix 소켓을 열고 요청이 있을 때만 중계 프로세스를 시작합니다. 60초간 연결이 없으면 중계 프로세스가 종료됩니다. Ollama 프로세스와 모델 메모리는 별도로 관리됩니다.

## 설치

프로젝트 루트에서 **일반 사용자**로 실행합니다. 이 예시는 Fedora의 systemd-socket-proxyd 경로와 개발 이미지의 UID 10001을 사용합니다. Docker 사용자 매핑 또는 SELinux 정책이 다르면 마운트 권한을 확인하세요.

```sh
curl --fail http://127.0.0.1:11434/api/version
mkdir -p -m 700 "$HOME/.local/share/duet-ledger-ollama" "$HOME/.config/systemd/user"
setfacl -m u:10001:--x "$HOME/.local/share/duet-ledger-ollama"
install -m 0644 scripts/ollama/duet-ledger-ollama.socket scripts/ollama/duet-ledger-ollama.service "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now duet-ledger-ollama.socket
curl --fail --unix-socket "$HOME/.local/share/duet-ledger-ollama/ollama.sock" http://localhost/api/version
```

소켓에 접근하는 프로그램은 Ollama API를 호출할 수 있습니다. 전용 디렉터리의 권한을 유지하고 신뢰하는 컨테이너에만 연결하세요. 로그인 전에도 서비스를 시작하려면 `loginctl enable-linger "$USER"`를 사용합니다. 이 설정은 해당 사용자의 systemd 전체에 적용됩니다.

개발 환경의 `.env.dev`에서 다음 두 값을 지정합니다. 첫 줄은 실제 홈 경로로 바꾸세요.

```dotenv
DUET_LEDGER_DEV_OLLAMA_DIR=/home/USERNAME/.local/share/duet-ledger-ollama
DUET_LEDGER_OLLAMA_BASE_URL=unix:///run/duet-ollama/ollama.sock
```

```sh
docker compose --env-file .env.dev -f compose.dev.yaml up -d --build --wait
```

**관리 → 영수증 AI → Ollama**에서 기본 주소를 사용하고 이미지 분석 모델을 선택하세요. 기존 주소를 저장한 경우 **기본 주소로 복원**을 누릅니다. 설정 저장 후 연결 테스트를 진행합니다.

## 연결 해제

듀엣의 설정을 다른 제공자로 변경하거나 AI를 끄세요. 위 환경 변수를 제거하고 개발용 Compose를 다시 적용하세요. 그다음 아래 명령으로 소켓과 중계 프로세스를 중지합니다.

```sh
systemctl --user disable --now duet-ledger-ollama.socket
systemctl --user stop duet-ledger-ollama.service
```

다른 사용자 서비스에서 로그인 전 실행을 사용하지 않고 이 작업으로 처음 활성화했다면 `loginctl disable-linger "$USER"`로 되돌릴 수 있습니다.
