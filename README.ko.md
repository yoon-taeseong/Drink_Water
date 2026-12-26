# Drink Water

[English](README.md) | 한국어

맥북 트랙패드로 물컵의 무게를 재서 하루에 마신 물의 양을 기록하는 macOS 앱입니다.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/home-mono.png">
  <img src="docs/home.png" alt="앱 화면. 점으로 그린 어항에 오늘 마신 물 1,260ml가 크게 보이고 금붕어가 헤엄친다. 아래에는 컵 목록, 오늘 기록, 달력이 있다.">
</picture>

빈 컵을 한 번 등록해 두고, 물을 새로 떠올 때마다 컵을 트랙패드에 올리면 `측정값 - 컵 무게`가 오늘 섭취량에 더해집니다. 하루 목표를 정하면 마신 만큼 점으로 그린 어항에 물이 차오릅니다.

앱 창을 열지 않아도 됩니다. 메뉴 막대의 컵 아이콘을 누르면 오늘 마신 물이 보이고, 거기서 바로 잴 수 있습니다. 목표를 채우면 아이콘에 금붕어가 나타납니다.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/popover-mono.png">
  <img src="docs/popover.png" alt="메뉴 막대에서 연 작은 창 두 개. 왼쪽은 1,260ml를 마셔 목표까지 740ml가 남았고, 오른쪽은 2,040ml로 목표를 채워 메뉴 막대의 컵 아이콘에 금붕어가 있다.">
</picture>

## 필요한 것

- Force Touch 트랙패드가 있는 Apple 칩 맥북 (MacBook Air M4 13인치에서만 확인했습니다)
- macOS 14 이상
- 유리컵처럼 금속이 아니고 30g보다 무거운 컵

## 설치와 실행

1. [Releases](https://github.com/yoon-taeseong/Drink_Water/releases)에서 `.dmg` 파일을 받아 엽니다.
2. "Drinking Water"를 "Applications" 폴더로 끌어다 놓고, 거기서 실행합니다.
3. Apple의 확인을 받지 않은 앱이라 처음에는 macOS가 막습니다. 시스템 설정 > 개인정보 보호 및 보안에서 "그래도 열기"를 누릅니다.

직접 빌드할 수도 있습니다. Swift 6 이상(Xcode에 포함)이 필요합니다.

```bash
git clone https://github.com/yoon-taeseong/Drink_Water.git
cd Drink_Water
scripts/build-app.sh
open "dist/Drinking Water.app"
```

## 사용법

처음 열면 앱이 아래 순서를 안내합니다. 중간에 앱을 꺼도 하던 단계에서 이어집니다.

1. Space를 누릅니다. 처음에는 **빈 컵**을 등록하고, 그다음부터는 물을 새로 떠올 때마다 물이 담긴 컵을 잽니다.
2. 트랙패드를 비우고 손가락 하나를 가볍게 댑니다.
3. 소리가 나면 손가락은 그대로 둔 채 컵을 올리고, 컵에서 손을 뗍니다.
4. 다시 소리가 나면 컵과 손가락을 치웁니다. 결과를 확인하고 Enter로 저장합니다. Space는 다시 재기, Esc는 취소입니다.

컵 무게로 클릭이 눌릴 수 있으니 재는 동안 커서는 앱 창(메뉴 막대에서 잴 때는 메뉴 막대에서 열린 창) 위에 두세요. 물이 노트북에 닿지 않게 컵 바닥을 닦고 올리세요.

### 컵 여러 개

- "컵 추가"로 컵을 더 등록합니다. 불이 켜진 컵이 지금 고른 컵이고, Space를 누르면 그 컵으로 잽니다.
- 숫자 키 1~9를 누르면 그 번호의 컵을 고르고 바로 잽니다.
- 컵을 두 번 누르거나 오른쪽 클릭하면 이름, 색상, 아이콘을 바꿀 수 있습니다.
- 컵 정보 창 왼쪽 아래의 "삭제"나 오른쪽 클릭 메뉴로 컵을 지웁니다. 마신 물 기록은 그대로 남습니다.

### 하루 목표

- "목표 정하기"에서 정합니다. 정하지 않아도 기록은 됩니다.
- 100ml부터 9,900ml까지 정할 수 있고, 정한 날부터 적용합니다. 지난날은 그날의 목표로 남습니다.
- 목표를 채우면 물이 숫자 위까지 차오르고 물고기가 세 마리가 됩니다.

### 지난 기록

- 작은 달력을 누르면 큰 달력이 열립니다. 날짜를 고르면 그날의 어항과 기록을 봅니다.
- 지난날을 보다가 재도 물은 오늘 기록에 저장됩니다.

### 메뉴 막대

- 메뉴 막대의 컵 아이콘에 목표를 채운 만큼 물이 찹니다. 목표를 채우면 컵 안에 금붕어가 나타납니다.
- 아이콘을 누르면 오늘 기록이 열립니다. 여기서도 컵을 고르고 Space나 숫자 키로 바로 잴 수 있습니다.
- 재는 동안에는 바깥을 눌러도 닫히지 않습니다. 키가 먹지 않으면 열린 창을 한 번 누르세요.
- 앱 창을 닫아도 앱은 메뉴 막대에 남습니다. 끝내려면 ⌘Q나 "종료"를 누르세요.

### 언어

- 맥의 언어를 따릅니다. 한국어 맥에서는 한국어로, 그 밖의 언어에서는 영어로 나옵니다.
- 이 앱만 바꾸려면 시스템 설정 > 일반 > 언어 및 지역 > 응용 프로그램에서 "Drinking Water"를 추가하고 언어를 고르세요.

### 다크 모드

- 맥을 다크 모드로 쓰면 앱이 흑백으로 바뀝니다. 바탕은 어두워지지 않고 밝은 회색입니다. 컵 색상도 회색으로 보이지만 고른 색은 그대로 저장됩니다.

![흑백으로 바뀐 앱 화면](docs/home-mono.png)

## 기록이 저장되는 곳

컵, 기록, 목표는 사용하는 맥에만 저장되고 밖으로 보내지 않습니다. 앱을 새로 빌드하거나 지워도 기록은 남습니다. 아래 명령은 앱을 종료한 뒤 실행하세요.

백업하기:

```bash
defaults export io.github.yoon-taeseong.DrinkingWater ~/Desktop/drinking-water.plist
```

백업한 파일로 되돌리기 (지금 기록은 파일의 내용으로 바뀝니다):

```bash
defaults import io.github.yoon-taeseong.DrinkingWater ~/Desktop/drinking-water.plist
```

모두 지우기 (되돌릴 수 없습니다):

```bash
defaults delete io.github.yoon-taeseong.DrinkingWater
```

## 정확도와 한계

- 떠온 물은 다 마신 것으로 계산합니다. 물이 남은 컵에 더 채워서 재면 남은 양이 두 번 더해집니다.
- 스테인리스 같은 금속 컵은 실제보다 훨씬 가볍게 나올 때가 있어 권장하지 않습니다.
- 저장한 기록을 지우거나 등록한 컵을 다시 재는 기능은 아직 없습니다. 컵을 잘못 쟀다면 지우고 새로 추가하세요.
- Apple의 비공개 프레임워크를 사용하므로 macOS 업데이트 뒤에 동작하지 않을 수 있습니다.

## 만든 이와 라이선스

이 프로젝트는 [MIT 라이선스](LICENSE)입니다. 다음 프로젝트 덕분에 만들 수 있었습니다.

- [TrackWeight](https://github.com/KrishKrosh/TrackWeight) (Krish Shah): 트랙패드로 무게를 재는 아이디어와 측정 방식
- [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) (Takuto Nakamura): 트랙패드 압력을 읽는 라이브러리. [Krish Shah의 포크](https://github.com/KrishKrosh/OpenMultitouchSupport)를 사용합니다.

두 프로젝트의 라이선스 전문은 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)에 있습니다.
