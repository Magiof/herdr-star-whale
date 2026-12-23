# 별고래

**Herdr 안에 사는 도트 고래와, 그 고래에 맞춘 작업 화면**

![밤하늘을 헤엄치는 별고래](preview/whale.gif)

![별고래 화면: 위에는 별고래, 왼쪽에는 Claude Code, 오른쪽에는 코드](preview/desk.png)

## 별고래

Claude Code가 지금 무엇을 하는지 고래를 보면 압니다.

![헤엄, 잠, 답 기다림, 별 뿜기](preview/moods.png)

| 고래 | 뜻 |
| :- | :- |
| 헤엄친다 | Claude가 일하는 중 |
| 눈을 감고 잔다 | 모두 쉬는 중 |
| 머리 위에 주황 별이 뜬다 | 내 답을 기다리는 중 |
| 별을 뿜는다 | 일이 끝남. 고래를 눌러도 뿜는다 |
| 몸의 별이 금빛으로 켜진다 | 오늘 커밋할 때마다 하나씩 |

## 오른쪽 브라우저

웹, 코드, 파일 목록을 Herdr 칸 안에서 탭으로 봅니다. macOS의 웹 화면(WebKit)을 그대로 써서 스크롤이 부드럽습니다.

```sh
pane-browser github.com          # 웹
pane-browser 도트 고래            # 검색
pane-browser src/main.swift:42   # 코드의 그 줄
pane-browser files               # 파일 목록
pane-browser --help              # 나머지
```

Claude Code에게 "오른쪽에 띄워줘"라고 시키려면 이 명령을 알려 주면 됩니다. 읽기, 누르기, 입력도 명령으로 할 수 있습니다.

## 책상

- 터미널, 웹, 파일, 사진을 화면 가장자리에 붙이거나 창처럼 띄웁니다
- 붙인 터미널을 끌어서 다른 칸의 위, 아래, 옆으로 옮깁니다
- 선택한 칸에 분홍 테두리가 생깁니다

## 색

고래 그림에서 뽑은 색을 Herdr와 Claude Code에 똑같이 씁니다. 바탕은 밤하늘, 강조는 고래의 배와 지느러미, 알림은 달빛입니다. 코드의 추가와 삭제는 빨강/초록 대신 파랑/자주로 구분합니다.

## 설치

준비물: macOS, [Herdr](https://herdr.dev) 데스크톱 앱, Xcode 명령줄 도구(`xcode-select --install`)

```sh
git clone https://github.com/Magiof/herdr-star-whale.git
cd herdr-star-whale
./install.sh
herdr-app do layout.switch '{"name":"star-whale"}'
```

Claude Code에서는 `/theme`을 열어 **별고래**를 고릅니다.

이미 있던 파일을 바꿀 때는 `~/.config/herdr-app/star-whale-backup/`에 먼저 백업합니다.

## 폴더

| 폴더 | 내용 |
| :- | :- |
| `star-whale/` | 고래 프로그램(`src`)과 그림(`art`). 그림은 코드로 그린다 |
| `pane-browser/` | 오른쪽 브라우저와 코드 화면 |
| `star-desk/` | 화면을 붙이고 띄우고 옮기는 Herdr 모드 |
| `layouts/`, `themes/` | Herdr 화면 배치와 색 |
| `claude/` | Claude Code 색 |

## 알려진 문제

- 붙인 터미널을 옮긴 뒤 화면에서 사라지는 일이 가끔 있습니다. 터미널은 꺼지지 않으며 `hc ls`로 찾을 수 있습니다.

코드 색칠에는 [highlight.js](https://highlightjs.org)(BSD-3-Clause)를 씁니다.
