# AMW 변경과 배포

기능 변경과 버전 발행은 별도 PR로 올립니다. 모든 PR의 대상은 `main`입니다.

## 코드 변경

`feat/…` 또는 `fix/…` 브랜치에서 앱 코드와 테스트를 함께 변경합니다. 사용자에게 배포할 변경이라면 `.changeset/` 아래에 고유한 이름의 Markdown 파일을 하나 추가합니다. 예를 들어 `.changeset/fix-cover.md`는 다음처럼 작성합니다.

```md
---
"amw": patch
---

곡을 빠르게 넘길 때 이전 앨범 커버가 남는 문제를 수정했습니다.
```

버그 수정은 `patch`, 새 기능은 `minor`, 호환성이 깨지는 변경은 `major`를 선택합니다. 설명은 GitHub 릴리스에 그대로 실리므로 사용자가 체감할 변화를 적습니다. 문서나 내부 정리만 바꾼다면 Changeset을 생략할 수 있습니다.

직접 파일을 작성하면 Node.js와 Bun은 필요 없습니다. CLI를 쓰려면 Node.js 24와 Bun 1.4.5에서 `bun install --frozen-lockfile --ignore-scripts` 후 `bun run changeset add`를 실행하세요. `bun run changeset status --verbose`로 다음 버전을, `bash Tests/ci-scope.sh`로 배포 조건을 확인할 수 있습니다.

Ubuntu에서 변경 범위를 판단한 뒤 `macos-26`에서 앱과 위젯을 컴파일하고 회귀 검사를 실행합니다. 이 단계에서는 DMG를 만들거나 업데이트 서명 키를 사용하지 않습니다. 같은 검사를 로컬에서 실행하려면 다음 명령을 사용하세요. 설치된 앱은 바뀌지 않습니다.

```sh
bash install.sh --check
bash Tools/test.sh
```

## 문서 변경

`README.md`, `CONTRIBUTING.md`, `LICENSE`, `LICENSE.md`와 `Docs/` 아래의 Markdown·PNG·JPG·WebP·SVG 파일만 바꾸면 Ubuntu에서 링크와 파일 경로를 확인합니다. 그 외 파일이 섞이면 코드 검사를 실행합니다.

## 버전 발행

1. 코드 PR을 `main`에 머지합니다. 미배포 Changeset이 있으면 **AMW release PR** 워크플로가 `changeset-release/main` 브랜치와 PR을 자동으로 만듭니다. 배포 전까지 추가로 머지한 변경도 같은 PR에 모입니다.
2. 릴리스 PR에서 `package.json`의 버전, `CHANGELOG.md`의 새 항목, 반영된 Changeset 삭제를 확인합니다. 자동 생성 브랜치에는 직접 커밋하지 마세요. 내용을 고치려면 `main` 대상 PR에서 해당 Changeset을 수정합니다. `Releases/`는 0.4.2까지의 기록으로 남겨 둡니다.
3. 배포할 때 릴리스 PR을 `main`에 머지합니다. **AMW** 워크플로가 머지 직전 상태에서 Changesets를 다시 실행해 결과를 대조합니다. 일치하면 `macos-26`에서 앱과 위젯을 빌드하고 DMG 검사, 회귀 검사, Sparkle 서명 및 검증을 실행합니다.
4. 머지 커밋에 `vX.Y.Z` 태그를 붙여 GitHub 릴리스를 발행합니다. `AMW-X.Y.Z-arm64.dmg`와 `appcast.xml`은 워크플로가 첨부하고, 소스 코드 ZIP과 tar.gz는 GitHub가 태그에서 생성합니다. npm에는 배포하지 않습니다.

머지하지 않고 닫은 PR, 코드 PR, 문서 PR에서는 배포하지 않습니다. 배포 중 문제가 생기면 같은 Actions 실행을 다시 실행하세요. 발행된 릴리스는 덮어쓰지 않습니다.

## 저장소 관리자 설정

- **Settings → Actions → General → Workflow permissions**에서 **Allow GitHub Actions to create and approve pull requests**를 켭니다. 기본 토큰 권한은 읽기 전용으로 두어도 됩니다. 릴리스 PR 생성 작업에만 `contents: write`와 `pull-requests: write`를 함께 부여하며, PR 승인과 머지는 사람이 합니다.
- **Settings → Secrets and variables → Actions**에 앱의 공개 키와 짝을 이루는 `AMW_SPARKLE_PRIVATE_KEY`를 등록합니다. Sparkle 서명은 자동 업데이트 검증용이며 Apple Developer ID 서명이나 공증이 아닙니다.
