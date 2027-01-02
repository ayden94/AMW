# PROJECT KNOWLEDGE BASE · AMW

**Generated:** 2027-01-02T12:51:16+09:00
**Base:** 1a2905c
**Branch:** feat/separate-playback-and-widget-roles

## 개요
Apple Silicon macOS 15 이상에서 Apple Music의 앨범 커버를 보여 주는 데스크톱 위젯이다.
WidgetKit 확장은 표지를 표시하고 별도의 AppKit 앱이 SwiftUI 조작 패널을 띄운다.
이 지도는 위 기준 커밋에 더해 재생·호버 리팩터링을 반영한다.

## 구조
```text
AMW/
├── Sources/            앱과 확장, 양쪽에 컴파일하는 Shared.swift
├── Tests/              독립 실행형 회귀 검사와 PR 분류 시나리오
├── Tools/              리소스 생성, 검증, 배포용 셸·Swift 도구
├── .changeset/         다음 릴리스에 반영할 변경 내역
├── .github/workflows/  PR 분류와 검사, 릴리스 PR 생성 및 발행
├── Releases/           0.4.2까지의 릴리스 기록
├── Widget.entitlements 확장 샌드박스의 파일 읽기 예외
└── install.sh          컴파일 대상, 번들 메타데이터, 설치·패키징 정의
```

## 작업별 출발점
| 작업 | 위치 | 확인할 사항 |
|---|---|---|
| 재생·호버 동작 | [Sources/AGENTS.md](Sources/AGENTS.md) | 상태 소유자, 지연 응답 처리, 창 판정 |
| 회귀 검사 선택 | [Tests/AGENTS.md](Tests/AGENTS.md) | 실행 환경과 테스트 데이터 격리 |
| 아이콘·패키지·업데이트 | [Tools/AGENTS.md](Tools/AGENTS.md) | 빌드 입력, 산출물, 서명 검증 |
| 사용자 동작·권한 | [README.md](README.md) | 위젯 연결, Option 키, 음악 앱 자동화 |
| PR·버전 발행 | [CONTRIBUTING.md](CONTRIBUTING.md) | 브랜치와 Changeset 작성 기준 |

## 코드 지도
SourceKit의 파일별 선언과 Swift 파서의 호출을 대조했다. 워크스페이스 참조 수는 미측정이다.

| 심볼 | 종류 | 위치 | 연결 대상 | 역할 |
|---|---|---|---|---|
| `AMW` | class | `Sources/AMW.swift` | `Music`, `Hover`, `SettingsWindow` | 앱 진입점과 이벤트 연결 |
| `AlbumWidget` | struct | `Sources/AlbumWidget.swift` | `AlbumProvider` | 확장 진입점과 타임라인 |
| `SnapshotStore` | struct | `Sources/Shared.swift` | `NowPlaying`, `AlbumProvider` | 앱과 확장 사이의 파일 계약 |
| `Music` | class | `Sources/Music.swift` | `MusicAutomation`, `NowPlaying` | 재생 요청과 갱신 순서 |
| `Hover` | class | `Sources/Hover.swift` | `WidgetLocator`, `Controls` | 패널 수명과 표시 |

## 개발 규칙
- SwiftPM이나 Xcode 프로젝트가 아니라 `install.sh`의 `swiftc` 호출이 빌드 정의다. 경고도 오류로 처리한다.
- Swift 파일을 추가하거나 이름을 바꾸면 앱·확장과 `Tools/test.sh`, `Tools/check-appearance.sh`의 대상별 목록을 점검한다.
- `feat/…` 또는 `fix/…`에서 코드와 검사를 함께 변경하고 PR 대상은 `main`으로 둔다.
- PR을 열기 전에 최신 `main`과 동기화하고 배포할 변경에는 `.changeset/`에 고유한 Markdown 파일을 추가한다.
- 패키지 이름은 `amw`다. 버그 수정은 `patch`, 새 기능은 `minor`, 호환성이 깨지는 변경은 `major`를 사용한다.

## 이 프로젝트에서 피할 일
- `Sources/*.swift`를 한 번에 컴파일하지 않는다. 앱과 확장에 각각 `@main`이 있다.
- 단순 검증에 인자 없는 `bash install.sh`를 쓰지 않는다. `~/Applications`에 설치하고 앱을 실행한다.
- 일반 변경 PR에서 `Releases/`를 수정하거나 자동 생성되는 릴리스 브랜치에 직접 커밋하지 않는다.

## 표기와 자원
- 사용자에게 보이는 설정·접근성 문구와 릴리스 설명은 한국어로 쓴다. Swift 식별자와 검사 출력은 영어를 사용한다.
- 위젯 URL `amw-widget://connect`는 확장에서 앱으로 전달된다. 변경 시 `install.sh`의 URL 등록도 맞춘다.

## 명령
Apple Silicon 맥에서 Command Line Tools와 `jq`가 필요하다. 최초 실행 시 Sparkle을 내려받으므로 아래 순서를 지킨다.

```bash
bash install.sh --check
bash Tools/test.sh
```

Changeset과 PR 분류는 Node.js 24와 `package.json`에서 지정한 Bun으로 따로 검사한다.

```bash
bun install --frozen-lockfile --ignore-scripts
bun run changeset status --since origin/main --verbose
bash Tests/ci-scope.sh
```

## 참고
- `.github/workflows/changesets.yml`이 `changeset-release/main` PR을 관리한다. `.github/workflows/release.yml`은 PR 검사와 릴리스 PR 머지 후 발행을 구분한다.
- `AGENTS.md`는 `Tools/check-release.sh`의 문서 전용 목록에 없다. 이 파일만 올린 PR도 코드 검사 대상으로 분류된다.
