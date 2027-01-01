# AMW 변경과 배포

기능 변경과 버전 발행은 별도 PR로 올립니다. 모든 PR의 대상은 `main`입니다.

## 코드 변경

`feat/…` 또는 `fix/…` 브랜치에서 앱 코드와 테스트를 함께 변경합니다. `Releases/`는 건드리지 않습니다. 문서도 함께 바꿀 수 있습니다.

Ubuntu에서 변경 범위를 판단한 뒤 `macos-26`에서 앱과 위젯을 컴파일하고 회귀 검사를 실행합니다. 이 단계에서는 DMG를 만들거나 업데이트 서명 키를 사용하지 않습니다. 같은 검사를 로컬에서 실행하려면 다음 명령을 사용하세요. 설치된 앱은 바뀌지 않습니다.

```sh
bash install.sh --check
bash Tools/test.sh
```

## 문서 변경

`README.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, `LICENSE`, `LICENSE.md`와 `Docs/` 아래의 Markdown·PNG·JPG·WebP·SVG 파일만 바꾸면 Ubuntu에서 링크와 파일 경로를 확인합니다. 그 외 파일이 섞이면 코드 검사도 실행합니다.

## 버전 발행

1. 배포할 코드 PR을 먼저 `main`에 머지합니다.
2. 최신 `main`에서 `release/vX.Y.Z` 브랜치를 만듭니다.
3. `Releases/X.Y.Z.md` **한 파일만** 추가해 사용자가 읽을 변경 내역을 씁니다. 브랜치와 버전 숫자를 맞추고 이전 버전보다 높은 버전을 사용하세요. 예: `release/v0.4.2` → `Releases/0.4.2.md`.
4. `release: vX.Y.Z` PR을 엽니다. Ubuntu에서 변경 파일과 버전을 검사합니다. 코드나 다른 파일이 섞이면 실패합니다.
5. 머지하면 Ubuntu에서 머지된 PR의 범위를 다시 확인하고, `macos-26`에서 머지 커밋의 DMG 생성과 회귀 검사, Sparkle 서명 및 검증을 한 번 실행합니다. Ubuntu에서 변경 내역, DMG와 `appcast.xml`을 GitHub Releases에 발행합니다. 소스 아카이브는 GitHub가 태그에서 생성합니다.

머지하지 않고 닫은 PR, 코드 PR, 문서 PR에서는 배포하지 않습니다. 배포 중 문제가 생기면 같은 Actions 실행을 다시 실행하세요. 발행된 릴리스는 덮어쓰지 않습니다.
