# 듀엣 가계부 · Duet Ledger

[English](README.en.md) · [매뉴얼](manual/ko/index.md) · [변경 기록](CHANGELOG.md) · [Android 앱](android/README.md)

Docker로 운영하는 개인·공유 가계부입니다. 계정 하나로 여러 가계부를 관리하고, 가계부 전체 또는 필요한 계좌만 공유할 수 있습니다.

- 수입·지출·이체, 검색·달력·통계, 영수증 첨부
- 조회자·편집자 권한, 여러 통화와 환율, 한국어·영어
- 모바일 웹·PWA, 오프라인 조회·입력·수정과 재연결 동기화
- REST API·MCP
- 컨테이너 하나와 SQLite, 서버 백업·복원

혼자 사용할 때는 공유 설정이 필요하지 않습니다. 공유를 시작할 때는 각자 계정을 만들고 초대합니다. 은행 자동 연동은 지원하지 않습니다. [오프라인 조회·입력과 동기화](manual/ko/offline.md)를 지원하며 앱을 다시 여는 오프라인 사용에는 HTTPS가 필요합니다.

## 설치

[Releases](https://github.com/daytivehq/duet-ledger/releases)에서 사용할 버전의 이미지 게시가 완료됐는지 확인합니다. 서버에서 다음 명령을 실행하고 `http://localhost:18088`로 접속합니다.

```bash
mkdir -p duet-ledger
cd duet-ledger
curl -fL https://raw.githubusercontent.com/daytivehq/duet-ledger/main/compose.yaml -o compose.yaml
docker compose up -d
```

Compose 파일의 `${…}`는 실행 시 적용되는 설정입니다. 포트와 접속 주소는 `.env`로 바꿀 수 있습니다.

**첫 계정이 관리자**가 됩니다. 신뢰하는 네트워크에서 계정을 만든 뒤 외부에 공개하세요. 다른 PC 접속·포트·HTTPS 설정은 [설치 안내](manual/ko/installation.md)를 참고하세요.

기존 설치는 [업데이트 안내](manual/ko/operations.md#업데이트)에 따라 백업 후 이미지 버전을 변경하세요. 게시된 버전은 [Releases](https://github.com/daytivehq/duet-ledger/releases)에서 확인할 수 있습니다.

## 매뉴얼

[설치](manual/ko/installation.md) · [사용법](manual/ko/usage.md) · [업데이트·백업·복원](manual/ko/operations.md) · [디자인 설정](manual/ko/appearance.md) · [오프라인·동기화](manual/ko/offline.md) · [영수증 AI](manual/ko/receipt-ai.md) · [API](manual/ko/api.md) · [MCP](manual/ko/mcp.md) · [문제 해결](manual/ko/troubleshooting.md)

앱의 사용자 메뉴 → **도움말 및 지원**에서도 볼 수 있습니다.

## 자료 보관

자료는 `duet-ledger-data` 볼륨에 저장됩니다. **`docker compose down -v`는 자료를 삭제할 수 있습니다.** 암호화 백업 파일과 백업 비밀번호를 안전하게 보관하세요. 새 백업은 별도 키 파일이 필요하지 않으며, 기존 ZIP 백업에는 원래 `master.key`가 필요합니다. [백업·복원 안내](manual/ko/operations.md#masterkey)를 확인하세요.

**기기의 미전송 기록은 서버 백업에 포함되지 않습니다.** 브라우저 자료를 삭제하거나 서버를 복원하기 전에 구름 아이콘에서 동기화하거나 대기 기록을 내보내세요.

[오류·기능 제안](https://github.com/daytivehq/duet-ledger/issues) · [보안 제보](SECURITY.md) · [기여](CONTRIBUTING.md)

[AGPL-3.0-only](LICENSE) · [서드파티 라이선스](web/public/third-party-licenses.txt)
