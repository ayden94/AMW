# Tests · 회귀 검사

## 범위
복잡도 8점. 각각 별도 프로세스로 실행하는 Swift 검사와 임시 Git 저장소를 사용하는 CI 검사를 관리한다.

## 검사 선택
| 상황 | 검사 | 관찰할 결과 |
|---|---|---|
| 창 겹침·클릭 연결 | `Geometry.swift` | 실제 패널 레벨과 합성 창 목록의 좌표·가림 결과 |
| 표지 인계·재생 시작 | `Geometry.swift` | `CoverHandoff`, `PlaybackStart`의 시간별 판단 |
| 보관함 버튼 조건 | `Geometry.swift` | `Snapshot`과 `LibraryRequest`의 허용·거부 결과 |
| 곡 전환·캐시·쓰기 실패 | `Playback.swift` | 전달할 스냅샷과 디스크에 저장된 스냅샷 |
| 업데이트 후 프로세스 | `WidgetRecoveryChecks.swift` | 이전 프로세스만 종료되고 교체본·무관한 프로세스는 생존 |
| 색상 선택·번들 보존 | `Appearance.swift` | 실제 리소스, 저장된 설정, 서명된 테스트 번들 |
| PR 분류·배포 조건 | `ci-scope.sh` | 합성 머지의 `kind`, 버전, 거부해야 할 변경 |

## 검사 작성
- `GeometryChecks`는 `(설명, Bool)` 목록을 끝까지 출력한 뒤 실패가 하나라도 있으면 종료 코드 1을 반환한다.
- 좌표 예제에는 WindowServer의 원본 사각형을 넣고, AppKit 기준의 기대 프레임은 별도로 정한다.
- 겹침은 가린 지점과 노출된 지점을 모두 검사한다. 화면 녹화 오버레이는 클릭을 받는 경우와 통과시키는 경우를 나눈다.
- `Player`로 조회 중인 곡이나 재생 상태를 바꾼다. `refresh`의 `now`에는 고정 시각을 넣어 재조회 경계를 검사한다.
- `SnapshotStore(file:)`에 임시 경로를 넘긴다. 저장 실패는 파일 자리에 디렉터리를 만든 뒤 복구해 재시도를 검증한다.
- `WidgetLink`에는 고유한 `UserDefaults` suite를 넘기고 종료 시 해당 도메인만 제거한다.
- `IdleWidget.swift`는 검사 대상 역할의 보조 실행 파일이다. `ready` 신호를 받은 뒤에만 모의 번들을 이동한다.
- 프로세스 검사에는 보조 실행 파일 경로가 첫 인자로 필요하다. `../Tools/test.sh`가 빌드 순서와 인자를 관리한다.
- 외형 검사는 `../Tools/check-appearance.sh`로 실행한다. 앱 번들 식별자와 리소스가 필요해 Swift 파일만 실행할 수 없다.
- 배포 테스트는 임시 저장소에서 PR을 구성한다. `../Tools/check-release.sh`의 분류 규칙을 바꾸면 거부 사례도 추가한다.

## 금지 사항
- 사용자의 실제 음악 보관함, `current.plist`, 설치된 AMW 번들을 회귀 검사에 사용하지 않는다.
- 실제 알림 센터나 설치된 위젯을 종료해 프로세스 정리 동작을 시험하지 않는다.
- `precondition`을 쓰는 재생 검사를 `-Ounchecked`로 빌드하지 않는다.
- 합성 창 검사 통과를 실제 데스크톱의 호버 애니메이션 검증으로 보고하지 않는다.
