# warp-claude-resume

Warp를 껐다 켜면 탭은 복원되지만, 그 안에서 돌던 Claude Code 세션은 종료된 채 빈 셸만 남습니다.
이 스크립트는 Warp가 탭을 복원할 때 각 탭에서 `claude --resume <세션ID>`를 자동으로 실행해 대화를 이어 줍니다.

Warp restores its tabs on restart, but not the Claude Code sessions that were running in them.
These scripts resume each session in its restored tab.

## 지원 환경

- Windows용 Warp + WSL + bash
- Claude Code CLI, `jq`
- Warp 설정의 **Restore windows, tabs, and panes on startup**이 켜져 있어야 합니다.

  Settings → Features → General에서 켭니다.

  ![Warp 설정의 Restore windows, tabs, and panes on startup 항목](docs/warp-restore-setting.png)

macOS/Linux용 Warp, zsh, fish에서는 동작하지 않습니다.

## 설치

```bash
git clone https://github.com/serpiko-git/warp-claude-resume.git
cd warp-claude-resume
./install.sh
```

`install.sh`가 하는 일:

1. `hook.sh`, `resume.bash`를 `~/.claude/warp-resume/`에 복사합니다.
2. `~/.claude/settings.json`에 SessionStart/SessionEnd 훅을 추가합니다. (백업: `settings.json.bak-warp-resume`)
3. `~/.bashrc` 끝에 `resume.bash`를 불러오는 두 줄을 추가합니다. (백업: `.bashrc.bak-warp-resume`)

설치 뒤에 새로 시작한 Claude Code 세션부터 적용됩니다.

## 동작 방식

| 상황 | 결과 |
|---|---|
| Warp를 종료했다가 다시 실행 | 복원된 탭마다 원래 세션이 자동으로 이어집니다 |
| Claude를 `/exit`, Ctrl+D로 직접 종료 | 다시 살아나지 않습니다 |
| Warp는 켜 둔 채 탭만 닫음 | 일부러 닫은 것으로 보고 되살리지 않습니다 |
| PC 재부팅, WSL 종료 | 다음에 Warp가 탭을 복원할 때 이어집니다 |

1. **기록** — Claude Code의 SessionStart 훅(`hook.sh start`)이 세션 ID, 셸의 작업 폴더, 실행 중인 `warp.exe`의 PID를 `~/.claude/warp-resume/live/<claude pid>`에 남깁니다.
2. **정리** — SessionEnd 훅(`hook.sh end`)이 종료 사유를 봅니다. 직접 종료(`prompt_input_exit` 등)면 기록을 지우고, 터미널이 닫혀서 끝난 경우(`other`)에는 남겨 둡니다.
3. **재개** — 새 Warp 셸의 첫 프롬프트에서 `resume.bash`가 같은 폴더에 남은 기록을 하나 가져와 `claude --resume <세션ID>`를 실행합니다. 기록에 적힌 `warp.exe`가 아직 실행 중이면 탭만 닫은 것이므로 기록을 버립니다.

Warp는 자기 입력창에서 실행한 명령만 "실행 중인 명령"으로 취급합니다. 그래서 `resume.bash`는 Warp의 bash 초기화 스크립트가 정의한 함수(`warp_precmd`, `warp_send_json_message`)로 Preexec 메시지를 직접 보낸 다음 Claude를 실행합니다.

## 알아 둘 점

- **같은 폴더에 탭이 여러 개인 경우** 남은 세션을 탭마다 하나씩 나눠 받습니다. 어느 탭이 어느 대화를 받을지는 원래와 다를 수 있습니다.
- **홈 폴더(`~`)의 세션**은 재개될 때도 Claude Code가 "Trust this folder?"를 묻습니다.
- **Warp 내부 구현에 의존합니다.** Warp v0.2026.06.10에서 확인했으며, Warp 업데이트로 초기화 스크립트가 바뀌면 동작하지 않을 수 있습니다.
- 14일이 지난 기록은 재개하지 않고 지웁니다.
- 실행 중이던 도구 호출이나 백그라운드 작업은 돌아오지 않습니다. 대화만 이어집니다.

## 끄기와 문제 확인

```bash
touch ~/.claude/warp-resume/disabled    # 자동 재개 끄기 (파일을 지우면 다시 켜짐)
cat ~/.claude/warp-resume/log           # 기록·재개 이력
```

## 제거

1. `~/.bashrc`에서 `warp-resume/resume.bash`를 불러오는 두 줄을 지웁니다.
2. `~/.claude/settings.json`의 SessionStart/SessionEnd에서 `warp-resume/hook.sh` 항목을 지웁니다.
3. `~/.claude/warp-resume/` 폴더를 지웁니다.

## 라이선스

[MIT](LICENSE)
