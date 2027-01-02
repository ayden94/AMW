# Tools · 빌드 보조 도구와 배포 검사

## 범위
초기 조사 시 복잡도 9점. 리소스 생성, 릴리스 판정, 디스크 이미지와 업데이트 피드 검증을 담당한다.

## 변경 위치
| 작업 | 파일 | 입력과 결과 |
|---|---|---|
| 아이콘 생성 | `Icon.swift` | 인자로 받은 iconset 안에 크기별 이미지, 부모에 색상별 PNG 생성 |
| Sparkle 준비 | `sparkle.sh` | 캐시한 아카이브도 SHA-256 확인 후 압축 해제 |
| 회귀 검사 구성 | `test.sh`, `check-appearance.sh` | 실행 파일별 컴파일과 임시 테스트 앱 서명 |
| 버전·노트 추출 | `version.sh`, `release-notes.sh` | `../package.json`의 버전과 `../CHANGELOG.md`의 해당 버전 본문 |
| PR 분류 | `check-release.sh` | 워크플로의 PR 환경을 읽어 `GITHUB_OUTPUT`에 `kind`와 `version` 기록 |
| 패키지 검증 | `check-dmg.sh` | 읽기 전용 마운트에서 버전·서명·아키텍처·Applications 링크 확인 |
| 업데이트 검증 | `sign-release.sh`, `VerifyFeed.swift` | 서명된 피드와 DMG를 검증한 뒤 피드를 `.build/`로 복사 |

## 스크립트 계약
- 셸 진입점은 자신의 위치를 기준으로 저장소 루트로 이동한다. `set -euo pipefail`에서 실패가 호출자에게 전달된다.
- `version.sh`와 `sparkle.sh`의 표준 출력은 다른 스크립트가 값으로 받는다. 진단은 표준 오류로 보낸다.
- `Icon.swift`의 `Finish`와 `../Sources/Shared.swift`의 `IconFinish`는 `Icon-` 및 `Standby-` 파일명의 접미사를 공유한다.
- Sparkle 버전 변경 시 다운로드 URL·체크섬과 `check-appearance.sh`, `sign-release.sh`의 고정 경로를 함께 확인한다.
- `check-release.sh`는 일반 로컬 명령이 아니다. PR 이벤트, 머지 SHA와 첫 부모가 필요하므로 `../Tests/ci-scope.sh`로 시험한다.
- 열린 PR의 비교 기준은 합성 머지 커밋의 첫 부모다. PR 생성 시점의 기준 SHA를 쓰면 이후에 머지된 변경까지 섞인다.
- 릴리스 PR은 첫 부모에서 Changesets를 다시 실행한 결과와 전체 트리를 대조한다. 변경 파일명만 확인하면 안 된다.
- `release-notes.sh`는 `## X.Y.Z`와 다음 같은 수준 제목 사이에서 목록 항목을 찾는다.
- 패키지 확인은 루트에서 `bash install.sh --dmg` 다음 `bash Tools/check-dmg.sh` 순서다.
- 피드 검증은 번들 ID, 버전, 다운로드 URL, 파일 길이, 피드와 아카이브의 서명을 확인한다.
- 피드 공개 키를 변경한다면 `VerifyFeed.swift`와 `../install.sh`의 `SUPublicEDKey`가 일치해야 한다.

## 금지 사항
- 컴파일 검사를 위해 `sign-release.sh`를 호출하지 않는다. 로컬에서는 키체인 계정, CI에서는 서명 키가 필요하다.
- 다운로드한 프레임워크 검증이나 DMG 마운트 해제용 `trap`을 생략하지 않는다.
- Sparkle 서명과 Apple Developer ID 서명·공증을 같은 절차로 설명하지 않는다.
