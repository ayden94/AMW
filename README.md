# AMW · Apple Music Widget

맥 데스크탑에 앨범 커버 한 장을 놓습니다. 커버에 포인터를 올리면 유리처럼 흐려진 커버 위에 곡 제목, 가수, 이전 곡 · 재생/일시정지 · 다음 곡 버튼이 나타납니다. 포인터가 벗어나면 커버만 남습니다.

## 다른 맥에 설치하기

macOS 15 이상과 macOS 15 이상 SDK가 포함된 Apple Command Line Tools가 필요합니다. 개발자 계정이나 별도 패키지 관리자는 필요하지 않습니다. Apple Silicon 및 macOS 27.3.1에서 확인했습니다. 다른 버전과 Intel 맥에서는 아직 실측하지 않았습니다.

1. 맥의 **음악** 앱에서 Apple Music에 로그인하고 곡을 재생합니다.
2. 터미널에서 `xcode-select -p`로 개발 도구가 있는지 확인합니다. 없다면 `xcode-select --install`로 설치를 마칩니다.
3. 이 비공개 저장소에 접근할 수 있는 GitHub 계정으로 인증한 뒤 다음을 실행합니다.

```sh
git clone https://github.com/ayden94/AMW.git
cd AMW
bash install.sh
```

Git 인증을 설정하지 않았다면 GitHub에서 **Code → Download ZIP**으로 받아 압축을 풀고, 터미널에서 `install.sh`가 있는 폴더로 이동해 `bash install.sh`를 실행해도 됩니다.

4. 설치 스크립트가 이 맥에서 앱을 빌드하고 로컬 서명한 뒤 `~/Applications/AMW.app`을 실행합니다. 음악 앱 제어 요청이 뜨면 허용하세요.
5. 바탕화면에서 우클릭 → **위젯 편집** → **AMW**를 검색해 작은 정사각형 위젯을 추가합니다.
6. 커버 중앙을 한 번 클릭한 뒤 마우스를 뺐다가 다시 올립니다. 위젯을 옮기거나 우클릭하려면 **⌥ Option**을 누른 채 조작하세요.

## 사용과 문제 해결

- AMW는 메뉴 막대의 레코드 아이콘으로 실행 상태를 확인하고 종료할 수 있습니다. 다시 시작하려면 응용 프로그램 폴더의 AMW를 열거나 커버를 클릭하세요.
- 로그인할 때마다 실행하려면 **시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램**에 `~/Applications/AMW.app`을 추가하세요. 설치 시 자동으로 등록하지 않습니다.
- 시스템이 창 이름을 숨기는 경우 AMW를 다시 실행하거나 데스크탑 위젯이 다시 생성될 때 커버를 한 번 더 클릭해야 합니다. 화면 녹화나 손쉬운 사용 권한을 부여할 필요는 없습니다.
- 재생이 되지 않으면 **시스템 설정 → 개인정보 보호 및 보안 → 자동화**에서 AMW의 음악 앱 제어 권한을 확인하고 AMW를 다시 실행하세요.
- 업데이트하려면 AMW를 종료하고 최신 소스에서 `bash install.sh`를 다시 실행합니다. 다른 맥에 앱 파일만 옮기는 대신 그 맥에서 빌드하세요. 배포용 공증을 받은 앱이 아닙니다.

## 동작 방식과 한계

- 커버와 배치는 네이티브 WidgetKit의 `systemSmall`이 담당합니다. 호버 조작부는 위젯 내부 버튼이 아니라 메뉴 막대 앱이 위젯 위에 잠시 표시하는 SwiftUI/AppKit 패널입니다. 위치 판별은 macOS의 알림 센터 창 구성에 의존하므로 OS 업데이트에 따라 달라질 수 있습니다.
- macOS 26 이상에서 해당 SDK와 Swift 6.2 이상으로 빌드하면 Apple의 투명한 Liquid Glass를 사용합니다. 이전 환경에서는 반투명 머티리얼을 사용합니다.
- AMW는 음악 앱의 상태 변경 알림을 받고, 누락에 대비해 3초 간격으로 상태를 확인합니다. WidgetKit이 갱신 요청을 늦출 수 있어 커버가 항상 즉시 바뀐다고 보장하지 않습니다. 음악 앱이 이미지를 제공하지 않으면 레코드 기호를 표시합니다.
- 곡을 바꾸자마자 포인터를 빼면 AMW는 버튼 대신 새 커버만 잠시 유지합니다. 위젯이 같은 버전의 커버를 공급하면 전환 시간을 두고 패널을 닫습니다. 응답이 없을 때는 5초 후 닫으며, 이 경우 이전 커버가 잠시 보일 수 있습니다.
- 재생과 곡 이동에는 Apple Events를 사용합니다. AMW는 화면을 촬영하지 않으며 포인터 위치와 창 정보를 대조합니다. 현재 곡 정보와 축소한 커버는 `~/Library/Application Support/AMW/current.plist` 한 파일에 덮어씁니다. 위젯은 이 폴더만 추가로 읽도록 설정했습니다. 별도 서버로 전송하지 않습니다.

## 개발용 검사

```sh
mkdir -p .build
swiftc -warnings-as-errors -parse-as-library Sources/{Shared,Music,Controls,Hover}.swift Tests/Geometry.swift -o .build/check-geometry
.build/check-geometry
```
