#!/bin/bash
# Claude Code SessionStart/SessionEnd hook (registered in ~/.claude/settings.json).
#
# Keeps one marker file per interactive Claude Code process running in a Warp
# tab: ~/.claude/warp-resume/live/<claude pid>. When Warp is closed the process
# dies but the marker stays, and resume.bash (sourced from ~/.bashrc) or
# resume.zsh (from ~/.zshrc) uses it to run `claude --resume <id>` in the tab
# Warp restores.
# Quitting Claude yourself removes the marker, so that session is not resumed.
#
# usage: hook.sh start|end      (hook JSON on stdin)

ev=$1
dir="$HOME/.claude/warp-resume"
live="$dir/live"
input=$(cat)

[ "$TERM_PROGRAM" = WarpTerminal ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0

# The claude process is the nearest ancestor named "claude".
pid=$PPID
found=
for _ in 1 2 3 4 5 6; do
    [ -r "/proc/$pid/comm" ] || break
    if [ "$(cat "/proc/$pid/comm")" = claude ]; then found=1; break; fi
    pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
    [ -n "$pid" ] && [ "$pid" -gt 1 ] || break
done
[ -n "$found" ] || exit 0

# Only a Claude that a person started in a terminal: its stdin is a tty and it
# was not launched from inside another Claude session.
case "$(readlink "/proc/$pid/fd/0" 2>/dev/null)" in /dev/pts/*) ;; *) exit 0 ;; esac
if grep -qz '^CLAUDECODE=1$' "/proc/$pid/environ" 2>/dev/null; then exit 0; fi

mkdir -p "$live"
session_id=$(jq -r '.session_id // empty' <<<"$input")
detail=$(jq -r '.source // .reason // empty' <<<"$input")
printf '%s %s pid=%s session=%s %s\n' "$(date '+%F %T')" "$ev" "$pid" "$session_id" "$detail" >>"$dir/log"
if [ "$(wc -l <"$dir/log")" -gt 400 ]; then
    tail -n 200 "$dir/log" >"$dir/log.tmp" && mv "$dir/log.tmp" "$dir/log"
fi

case "$ev" in
start)
    [ -n "$session_id" ] || exit 0
    # The directory of the shell that launched Claude: the one Warp restores.
    shell_pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
    shell_cwd=$(readlink "/proc/$shell_pid/cwd" 2>/dev/null)
    [ -n "$shell_cwd" ] || shell_cwd=$(jq -r '.cwd // empty' <<<"$input")
    # Set by workdir.sh when Claude runs in another directory than the tab's.
    tab_dir=${CLAUDE_WARP_TAB_DIR:-$shell_cwd}
    # The running Warp app's Windows process ids. resume.bash compares them with
    # the ones it sees, to tell "Warp was restarted" from "this tab was closed".
    warp_pids=$(/mnt/c/Windows/System32/tasklist.exe /FI 'IMAGENAME eq warp.exe' /FO CSV /NH 2>/dev/null |
        awk -F'"' '$4 ~ /^[0-9]+$/ {printf "%s ", $4}')
    printf '%s\n%s\n%s\n%s\n%s\n' "$session_id" "$shell_cwd" "$(cat /proc/sys/kernel/random/boot_id)" "$warp_pids" "$tab_dir" >"$live/$pid.tmp" &&
        mv "$live/$pid.tmp" "$live/$pid"
    ;;
end)
    case "$detail" in
    # clear/resume: the same process carries on with another conversation, and
    # the SessionStart that follows rewrites the marker.
    # other: the terminal went away under Claude (Warp or the tab was closed).
    clear | resume | other) ;;
    # Anything else (/exit, Ctrl+D, logout) is the person quitting.
    *) rm -f "$live/$pid" ;;
    esac
    ;;
esac
exit 0
