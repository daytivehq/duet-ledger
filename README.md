# 듀엣 가계부 · Duet Ledger

[English](README.en.md) · [매뉴얼](manual/ko/index.md) · [변경 기록](CHANGELOG.md) · [Android 앱](android/README.md)

듀엣 가계부는 가족이나 개인이 자기 서버에 설치해 쓰는 가계부입니다. 은행 거래는 직접 기록합니다. 현금·카드·은행 계좌를 한곳에서 관리하고, 가족과 필요한 가계부나 계좌만 공유할 수 있습니다.

- 지출·수입·이체를 기록하고 월별 내역과 통계를 봅니다.
- 휴대폰에서는 하단 **+** 버튼으로 빠르게 기록합니다. 공유 기능을 쓰면 **모아 보기·개인·공유** 버튼이 나타납니다.
- 영수증 사진을 첨부하거나, [영수증 AI](manual/ko/receipt-ai.md)를 켜고 사진에서 금액·날짜·결제 시각을 읽어 지출을 작성할 수 있습니다.

## 처음 시작하기

**이미 서버 주소를 받았다면** 브라우저에서 그 주소를 열고 로그인하세요. 계정이 없다면 서버 운영자에게 가입 방법을 물어보세요. 로그인 후 [첫 지출 기록하기](manual/ko/usage.md#첫-지출-기록하기)부터 따라 하면 됩니다.

**직접 서버를 설치한다면** Docker와 Compose가 필요합니다. 최신 안정 버전은 [v0.8.3](https://github.com/daytivehq/duet-ledger/releases/tag/v0.8.3)입니다. [설치 안내](manual/ko/installation.md)에 따라 서버를 시작하고, [기존 서버 업데이트](manual/ko/operations.md#업데이트)는 백업 후 진행하세요.

## 매뉴얼

[설치](manual/ko/installation.md) · [사용법](manual/ko/usage.md) · [업데이트·백업·복원](manual/ko/operations.md) · [디자인 설정](manual/ko/appearance.md) · [오프라인·동기화](manual/ko/offline.md) · [영수증 AI](manual/ko/receipt-ai.md) · [API](manual/ko/api.md) · [MCP](manual/ko/mcp.md) · [문제 해결](manual/ko/troubleshooting.md)

앱의 사용자 메뉴 → **도움말 및 지원**에서도 볼 수 있습니다.

## 자료 보관

자료는 `duet-ledger-data` 볼륨에 저장됩니다. **`docker compose down -v`는 자료를 삭제할 수 있습니다.** 암호화 백업 파일과 백업 비밀번호를 안전하게 보관하세요. 새 백업은 별도 키 파일이 필요하지 않으며, 기존 ZIP 백업에는 원래 `master.key`가 필요합니다. [백업·복원 안내](manual/ko/operations.md#masterkey)를 확인하세요.

**기기의 미전송 기록은 서버 백업에 포함되지 않습니다.** 브라우저 자료를 삭제하거나 서버를 복원하기 전에 구름 아이콘에서 동기화하거나 대기 기록을 내보내세요.

[오류·기능 제안](https://github.com/daytivehq/duet-ledger/issues) · [보안 제보](SECURITY.md) · [기여](CONTRIBUTING.md)

[AGPL-3.0-only](LICENSE) · [서드파티 라이선스](web/public/third-party-licenses.txt)
