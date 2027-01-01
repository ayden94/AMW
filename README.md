<p align="center">
  <img src="Docs/icon.png" width="96" height="96" alt="">
</p>
<h1 align="center">AMW · Apple Music Widget</h1>
<p align="center">
  맥 바탕화면에는 앨범 커버만. 마우스를 올리면 재생 버튼이 나타납니다.
</p>
<p align="center">
  <a href="https://github.com/ayden94/AMW/releases/latest"><strong>최신 DMG 다운로드</strong></a> ·
  <a href="https://github.com/ayden94/AMW/releases">변경 내역</a> ·
  <a href="https://github.com/ayden94/AMW/issues">문제 신고</a>
</p>
<p align="center">Apple Silicon 전용 · macOS 15 이상 · Apple Music</p>

## 설치하기

1. [최신 릴리스](https://github.com/ayden94/AMW/releases/latest)의 **Assets**에서 `AMW-버전-arm64.dmg`를 받으세요. `appcast.xml`은 앱이 업데이트를 확인할 때 쓰는 파일입니다.
2. DMG를 열고 **AMW를 Applications(응용 프로그램) 폴더로 드래그**하세요. 복사가 끝나면 디스크 이미지를 추출하세요.
3. 응용 프로그램에서 **AMW**를 여세요. 음악 앱을 제어해도 되는지 묻는 창이 뜨면 허용하세요.
4. 바탕화면을 우클릭하고 **위젯 편집 → AMW**를 선택하세요. 원하는 자리에 놓고 커버를 한 번 클릭하면 준비가 끝납니다.

> AMW는 Apple의 Developer ID 서명과 공증을 받지 않았습니다. 처음 실행할 때 macOS가 차단하면 파일의 출처를 확인한 뒤 [Apple의 앱 열기 안내](https://support.apple.com/ko-kr/102445)를 참고하세요.

## 커버 위에서 음악 제어하기

포인터를 올리면 앨범 커버가 흐려지고 곡명, 가수, 버튼 다섯 개가 나타납니다. 포인터를 빼면 원래 크기의 커버만 남습니다.

- **셔플**은 왼쪽 끝에 있습니다. 켜면 버튼이 밝아집니다.
- 가운데 **이전 곡 · 재생/일시정지 · 다음 곡**으로 음악을 제어합니다. 재생할 곡이 없을 때 ▶를 누르면 음악 앱을 열고 보관함의 노래를 임의 재생합니다. 일시정지한 곡은 이어서 재생합니다.
- 오른쪽 **＋**는 현재 곡을 보관함에 추가하고, **✓**는 보관함에서 제거합니다. 변경을 확인하는 동안에는 회전 표시가 나타납니다. 제거하면 동기화된 다른 기기와 플레이리스트에도 영향을 줄 수 있습니다.
- **제목이나 버튼 바깥**을 클릭하면 음악 앱이 열립니다. 위젯을 옮기거나 우클릭할 때는 **⌥ Option**을 누르세요.

## 설정과 업데이트

Finder에서 AMW를 열면 관리 패널이 나타납니다. 패널을 닫아도 위젯은 계속 작동합니다. 메뉴 막대나 Dock에 아이콘을 두지 않으므로, 완전히 종료하려면 패널에서 **AMW 종료**를 누르세요.

<p align="center">
  <img src="Docs/panel.png" width="536" alt="AMW 0.4.0 관리 패널. 업데이트 확인과 자동 확인 스위치, 흑백·흑빨·흑청 아이콘 선택, 준비 중인 기기 연결 영역이 보입니다.">
</p>

- **업데이트:** 0.4.0부터 새 버전을 자동으로 확인합니다. 바로 확인하려면 **업데이트 확인**을 누르세요. 새 버전이 있으면 변경 내역을 보고 설치를 선택할 수 있습니다. 0.3.0 사용자는 한 번만 DMG로 앱을 교체하세요.
- **아이콘:** 흑백·흑빨·흑청 중 하나를 고르세요. 선택한 색은 실행 중인 앱과 음악이 없을 때의 레코드에 적용됩니다. 앨범 커버는 원래 색을 유지합니다.
- **기기 연결:** 아직 준비 중입니다. 현재 버전은 스마트폰 연결용 서버를 실행하지 않습니다.

## 문제가 생기면

### 커버에 마우스를 올려도 버튼이 안 보여요

응용 프로그램에서 AMW를 실행하고 위젯을 한 번 클릭한 뒤 마우스를 뺐다가 다시 올리세요. DMG 안의 앱이나 `~/Applications`에 설치한 이전 앱이 동시에 실행되고 있지 않은지 확인하세요.

### 위젯이 사라졌어요

먼저 AMW 관리 패널에서 업데이트를 확인하세요. 앱을 업데이트해도 바탕화면에 위젯이 보이지 않으면 **위젯 편집 → AMW**에서 다시 추가하세요.

### 음악이 재생되지 않아요

음악 앱에서 곡을 재생할 수 있는지 확인하세요. **시스템 설정 → 개인정보 보호 및 보안 → 자동화**에서 AMW의 음악 앱 제어를 허용한 뒤 AMW를 다시 여세요.

### 맥을 켤 때마다 실행하려면요?

**시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램**에서 AMW를 추가하세요. 설치 시 자동으로 등록하지 않습니다.

## 동작 방식과 개인정보

바탕화면 배치와 커버는 macOS의 작은 정사각형 WidgetKit 위젯이 담당합니다. AMW는 포인터 위치와 창 정보를 비교해 위젯 위에 SwiftUI 조작부를 잠시 띄웁니다. 화면을 녹화하지 않습니다. macOS 26 이상에서는 버튼에 Liquid Glass를 사용합니다.

AMW는 Apple Events로 음악 앱을 제어하고, 현재 곡 정보와 축소한 커버를 `~/Library/Application Support/AMW/current.plist`에 덮어씁니다. 청취 기록이나 커버를 AMW 서버로 전송하지 않습니다. 업데이트 확인에는 GitHub Releases와 [Sparkle](https://sparkle-project.org/)을 사용합니다. 앱은 업데이트 피드와 설치 파일의 서명을 확인합니다.

<details>
<summary><strong>소스에서 빌드하고 배포하기</strong></summary>

Apple Silicon 맥에 Apple Command Line Tools와 macOS 15 이상 SDK가 필요합니다. 저장소 루트에서 아래 명령을 실행하세요. 빌드할 때 지정한 버전의 Sparkle을 내려받고 SHA-256 체크섬을 검증합니다.

```sh
bash install.sh --dmg
bash Tools/check-dmg.sh
bash Tools/check-appearance.sh
swiftc -warnings-as-errors -parse-as-library Sources/{Shared,Music,Controls,Hover}.swift Tests/Geometry.swift -o .build/check-geometry
.build/check-geometry
```

`--dmg`는 `.build/`에 설치 파일만 만듭니다. `bash install.sh`는 현재 사용자 폴더에 직접 설치하므로 기존 공용 설치본과 함께 사용하지 마세요.

새 버전은 `release/vX.Y.Z` 브랜치에 `Releases/X.Y.Z.md`를 하나 추가하고 `main` 대상으로 PR을 엽니다. 파일명이 버전이고 본문은 릴리스 노트입니다. 머지 후 GitHub Actions가 해당 커밋으로 DMG를 만들고, 저장소 전용 키로 DMG와 업데이트 피드에 서명합니다. 두 파일이 모두 검증돼야 릴리스가 공개됩니다. 소스 ZIP과 tar.gz는 같은 태그에서 받을 수 있습니다. 일반 PR은 릴리스를 만들지 않습니다.

</details>
