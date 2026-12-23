# 설치

[매뉴얼 홈](index.md) · [운영](operations.md)

## 준비

Docker와 Compose가 설치된 PC나 서버가 필요합니다. 터미널에서 `docker compose version`으로 확인하세요. Docker는 서버에 맞는 AMD64 또는 ARM64 이미지를 내려받습니다.

## Docker Compose

새로 설치할 때 빈 폴더에서 다음 명령을 실행하세요. 기존 설치에는 [업데이트 안내](operations.md#업데이트)를 사용하세요.

```bash
mkdir -p duet-ledger
cd duet-ledger
curl -fL https://raw.githubusercontent.com/daytivehq/duet-ledger/main/compose.yaml -o compose.yaml
curl -fL https://raw.githubusercontent.com/daytivehq/duet-ledger/main/.env.example -o .env.example
docker compose up -d
docker compose ps
```

1. 서버와 같은 PC의 브라우저에서 `http://localhost:18088`을 엽니다.
2. 첫 계정을 만듭니다. 이 계정이 관리자이며 개인 가계부가 함께 만들어집니다.
3. 로그인한 뒤 [계좌를 만들고 첫 지출을 기록합니다](usage.md#첫-지출-기록하기).

서버가 다른 PC에 있다면 아래 접속 주소 설정을 먼저 확인하세요. 인터넷에 공개하기 전 첫 관리자 계정을 만드세요.

## 접속 주소와 포트

기본 주소는 서버 자체에서만 열립니다. 다른 기기에서 접속하거나 포트를 바꾸려면 Compose 파일이 있는 폴더에서 `cp .env.example .env`를 실행하고 필요한 값만 수정하세요. 이미 `.env`가 있으면 기존 파일을 편집하세요.

| 변수                          | 용도                                        |
| ----------------------------- | ------------------------------------------- |
| `DUET_LEDGER_IMAGE`           | 이미지와 버전. 기본값은 Compose의 지정 버전 |
| `DUET_LEDGER_BIND`            | 접속을 받을 서버 주소                       |
| `DUET_LEDGER_PORT`            | 호스트 포트. 기본 18088                     |
| `DUET_LEDGER_PUBLIC_URL`      | HTTPS 접속 주소                             |
| `DUET_LEDGER_SECURE_COOKIE`   | HTTPS 운영 시 `true`                        |
| `DUET_LEDGER_TRUSTED_PROXIES` | 신뢰할 프록시 IP·CIDR. 기본값은 비워 둠     |

다른 PC에서 포트 18888로 접속하는 예시:

```dotenv
DUET_LEDGER_BIND=0.0.0.0
DUET_LEDGER_PORT=18888
```

변경 후 `docker compose up -d`를 실행하고 `http://서버IP:18888`로 접속합니다. 방화벽에서도 포트 접근이 허용되어야 합니다. 특정 네트워크에만 열려면 `DUET_LEDGER_BIND`에 서버의 해당 IP를 지정하세요. 컨테이너 내부 포트 8080은 유지합니다.

## `${…}`와 기본값

`curl`은 Compose 파일을 그대로 저장합니다. 파일의 `${변수:-기본값}`은 오류가 아니라 Docker Compose의 설정 문법입니다. `.env`나 실행 환경에 값이 없으면 `:-` 뒤의 기본값을 사용합니다. 파일을 다시 써서 값을 치환하는 방식은 아닙니다.

예를 들어 `${DUET_LEDGER_IMAGE:-ghcr.io/daytivehq/duet-ledger:0.8.3}`은 기본 이미지 `ghcr.io/daytivehq/duet-ledger:0.8.3`을 사용합니다. `DUET_LEDGER_BIND`의 기본값은 `127.0.0.1`, `DUET_LEDGER_PORT`는 `18088`입니다. 같은 이름의 터미널 환경변수가 있으면 `.env`보다 우선합니다.

```bash
docker compose config
```

이 명령은 실제 적용되는 이미지·포트·환경변수를 출력합니다. 파일 편집기에는 `${…}`가 그대로 보여도 정상입니다. Docker 관리 화면을 사용한다면 같은 Compose 내용을 붙여 넣고 해당 화면에서 환경변수를 설정해도 됩니다. Git 저장소 복제나 소스 빌드는 필요하지 않습니다.

## HTTPS와 PWA

인터넷에 공개할 때는 신뢰할 수 있는 인증서를 사용하는 역방향 프록시로 HTTPS를 구성합니다. 앱을 도메인의 루트 경로에 연결하고 원래 `Host`와 `/api/`, `/mcp` 요청을 전달하세요.

```dotenv
DUET_LEDGER_PUBLIC_URL=https://ledger.example.com
DUET_LEDGER_SECURE_COOKIE=true
```

`PUBLIC_URL`은 경로와 끝의 `/` 없는 실제 접속 주소입니다. HTTPS 준비 전에 보안 쿠키를 켜면 HTTP 로그인이 유지되지 않을 수 있습니다.

PWA 설치는 신뢰할 수 있는 HTTPS 주소로 접속한 뒤 브라우저의 앱 설치 메뉴를 사용합니다. VPN으로 연결해도 주소가 일반 HTTP이면 설치가 제한될 수 있습니다. 오프라인 조회·입력과 동기화는 [오프라인 안내](offline.md)를 참고하세요.

## 프록시와 로그인 제한

기본값은 전달 헤더를 신뢰하지 않습니다. 프록시를 사용하는 경우에만 `DUET_LEDGER_TRUSTED_PROXIES`에 앱에 직접 연결하는 프록시의 정확한 IP 또는 CIDR을 쉼표로 구분해 지정할 수 있습니다. 프록시는 `X-Forwarded-For`에 실제 접속자 주소를 설정하거나 덧붙여야 합니다. 앱은 오른쪽부터 확인해 신뢰하지 않는 첫 주소를 사용합니다.

전체 인터넷을 신뢰하도록 설정하지 마세요. 프록시 주소를 확인하지 못했다면 비워 두세요. 정상 로그인은 실패 횟수에 포함하지 않습니다. 실패는 10분 동안 계정당 30회, 접속자 IP당 전체 300회로 제한합니다. 같은 프록시를 사용하는 정상 사용자 간 간섭을 줄이면서 계정을 바꿔 가는 대량 시도도 제한합니다.

## 저장 자료

설치 폴더에는 Compose와 `.env`가 있고, 실제 자료는 Docker의 `duet-ledger-data` 볼륨에 보관하며 컨테이너 교체 후에도 유지됩니다. **볼륨을 삭제하면 자료를 잃을 수 있습니다.** 업데이트·백업·복원은 [운영 안내](operations.md)를 따르세요.
