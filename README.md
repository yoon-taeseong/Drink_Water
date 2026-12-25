# Drinking Water

맥북 트랙패드로 물컵의 무게를 재서 오늘 마신 물의 양을 기록하는 macOS 앱입니다.

빈 컵을 한 번 등록해 두고, 물을 새로 떠올 때마다 컵을 트랙패드에 올리면 `측정값 - 컵 무게`가 오늘 섭취량에 더해집니다.

## 필요한 것

- Force Touch 트랙패드가 있는 맥북 (MacBook Air M4 13인치에서만 확인했습니다)
- macOS 14 이상
- Swift 6 이상 (Xcode에 포함)
- 유리컵처럼 금속이 아니고 30g보다 무거운 컵

## 설치와 실행

```bash
git clone https://github.com/yoon-taeseong/Drinking_Water.git
cd Drinking_Water
scripts/build-app.sh
open "dist/Drinking Water.app"
```

## 사용법

1. 처음 한 번, Space를 눌러 **빈 컵**을 등록합니다.
2. 물을 새로 떠오면 Space를 눌러 물이 담긴 컵을 잽니다.
3. 결과를 확인하고 Enter로 저장합니다. Space는 다시 재기, Esc는 취소입니다.

재는 순서는 두 경우 모두 같습니다.

1. 트랙패드를 비우고 손가락 하나를 가볍게 댑니다.
2. 소리가 나면 손가락은 그대로 둔 채 컵을 올리고, 컵에서 손을 뗍니다.
3. 다시 소리가 나면 끝입니다. 컵과 손가락을 치웁니다.

컵 무게로 클릭이 눌릴 수 있으니 재는 동안 커서는 앱 창 위에 두세요. 물이 노트북에 닿지 않게 컵 바닥을 닦고 올리세요.

## 정확도와 한계

- 유리컵에 담은 물 약 210ml가 앱에서 216ml로 나왔습니다. 한 기기에서 확인한 값이고, 500ml는 확인하지 않았습니다. 의료 목적으로 쓰지 마세요.
- 떠온 물은 다 마신 것으로 계산합니다. 물이 남은 컵에 더 채워서 재면 남은 양이 두 번 더해집니다.
- 스테인리스 같은 금속 컵은 실제보다 훨씬 가볍게 나올 때가 있어 지원하지 않습니다.
- 저장한 기록을 지우는 기능은 아직 없습니다.
- Apple의 비공개 프레임워크를 사용하므로 macOS 업데이트 뒤에 동작하지 않을 수 있습니다.

## 개발

```bash
swift test
```

계산 방식, 측정 흐름, 실험 결과는 [docs/DESIGN.md](docs/DESIGN.md)에 있습니다.

## 만든 이와 라이선스

이 프로젝트는 [MIT 라이선스](LICENSE)입니다. 다음 프로젝트 덕분에 만들 수 있었습니다.

- [TrackWeight](https://github.com/KrishKrosh/TrackWeight) (Krish Shah): 트랙패드로 무게를 재는 아이디어와 측정 방식
- [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) (Takuto Nakamura): 트랙패드 압력을 읽는 라이브러리. [Krish Shah의 포크](https://github.com/KrishKrosh/OpenMultitouchSupport)를 사용합니다.

두 프로젝트의 라이선스 전문은 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)에 있습니다.
