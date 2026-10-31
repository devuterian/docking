<div align="center">

<img src="assets/icon.svg" width="180" alt="Docking 아이콘" />

# Docking

### SD 카드를 꽂으면 NAS 복사, Google 포토 업로드, Lightroom 등록까지 한 번에

**한국어** | [English](README.en.md) | [日本語](README.ja.md)

</div>

카메라 카드를 Mac에 꽂으면 메뉴 막대에서 작은 창이 떠요. 어디에 복사할지, Google 포토에 올릴지, Lightroom Classic에 넣을지 고르고 시작을 누르면 끝입니다. 같은 카드를 다시 꽂으면 이미 처리한 파일은 건너뛰어요.

원래 제 작업용으로 만든 거라 제 작업 흐름에 맞춰져 있어요. 그래도 설정만 바꾸면 다른 분도 쓸 수 있게 정리했습니다.

## 기능

- 카드를 꽂으면 새 파일만 골라서 묻기 창을 띄우거나 바로 시작
- NAS나 외장 드라이브에 촬영 날짜별(`2026/2026-10-14`)로 복사, xxHash로 복사본 검증
- NAS가 안 붙어 있으면 SMB 주소로 자동 연결
- [gotohp](https://github.com/xob0t/gotohp)로 Google 포토 업로드(앨범, 라이브 포토 짝 맞추기, 속도 제한)
- 복사한 폴더를 Lightroom Classic에 등록(같이 들어 있는 플러그인 사용)
- 집인지 밖인지 판단: 근처 집 Wi-Fi 이름, 안 되면 Tailscale로 NAS에 내부 주소로 붙어 있는지
- 밖에서는 업로드를 미루거나 사진만 올리고, 로컬 드라이브에 받아 둔 폴더는 집에 오면 NAS로 옮김
- 옮길 때 Lightroom 카탈로그의 폴더 위치도 같이 바꿔서 보정, 별점, 키워드가 그대로 따라감
- 복사와 업로드가 다 확인된 카드는 비우기(확인한 카메라 파일만 지우기, 또는 exFAT로 포맷)
- DJI처럼 USB로 붙이는 카메라도 인식
- 한국어, 영어

## 호환

- macOS 15 이상
- Google 포토 업로드: [gotohp](https://github.com/xob0t/gotohp) 앱이 설치돼 있고 계정이 로그인돼 있어야 해요
- Lightroom 등록: Lightroom Classic
- Tailscale은 선택이에요. Wi-Fi 이름을 못 읽을 때(유선 연결 등)만 씁니다

## 빌드

[XcodeGen](https://github.com/yonaskolb/XcodeGen)과 Xcode가 필요해요.

```sh
brew install xcodegen
./scripts/build.sh            # build/Docking.app
./scripts/build.sh --install  # /Applications/Docking.app에도 넣기
```

기본은 임시 서명(`-`)이에요. 임시 서명이면 빌드할 때마다 macOS가 다른 앱으로 보고 이동식 볼륨 접근 권한을 다시 물어요. 갖고 있는 서명 인증서가 있으면 이렇게 넘기세요.

```sh
DOCKING_SIGN_IDENTITY="Apple Development: 이름 (팀ID)" ./scripts/build.sh --install
```

## 설정

처음 켜면 메뉴 막대 아이콘에서 설정을 열어 아래부터 맞춰 주세요.

- **복사**: 복사할 곳 세 개(NAS, 드라이브 두 개)의 폴더를 고르고, NAS 주소(`smb://user@nas.local/photo`)를 넣어요. 주소를 비워 두면 NAS를 자동으로 붙이지 않아요.
- **네트워크**: 집 Wi-Fi 이름을 쉼표로 넣어요. Wi-Fi 이름을 읽으려면 위치 권한이 필요해요.
- **Google 포토**: gotohp에 로그인된 계정 중 올릴 계정을 골라요.
- **Lightroom**: 켜 두면 플러그인을 `~/Library/Application Support/Adobe/Lightroom/Modules`에 알아서 설치해요.

## 주의 사항

- **SD 카드 이름을 용량으로 바꿔요.** 256GB 카드는 `256GB`, 1TB 카드는 `1TB`가 됩니다. 카드 슬롯에 꽂은 카드만 바꾸고, USB로 붙인 카메라는 그대로 둬요.
- **카드 비우기에서 포맷을 고르면 카드 전체가 지워져요.** 복사한 곳에 같은 파일이 지금 있는지 다시 확인한 다음에만 할 수 있지만, `DCIM` 같은 카메라 폴더 밖에 있는 파일도 같이 사라지니 비우기 화면에 뜨는 목록을 꼭 보세요. 카메라 파일만 지우는 쪽은 다른 파일을 그대로 둡니다.
- Lightroom 카탈로그 위치를 바꾸는 건 Lightroom이 꺼져 있을 때만 해요. 바꾸기 전에 카탈로그 옆 `Docking Backups` 폴더에 백업을 만들어요(최근 3개).

## 라이선스

[MIT](LICENSE)
