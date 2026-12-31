#!/bin/bash
# Installs warp-claude-resume for the current user:
#   - copies the scripts to ~/.claude/warp-resume/
#   - registers the SessionStart/SessionEnd hooks in ~/.claude/settings.json
#   - sources resume.bash from ~/.bashrc and/or resume.zsh from ~/.zshrc
# Safe to run again; it only adds what is missing.
#
# usage: ./install.sh [--workdir DIR]
#   --workdir DIR   make a plain `claude` typed in ~ start in DIR (see workdir.sh)
set -euo pipefail

workdir=
while [ $# -gt 0 ]; do
    case "$1" in
    --workdir)
        [ -n "${2:-}" ] || { echo "--workdir needs a directory" >&2; exit 1; }
        workdir=$2
        shift 2
        ;;
    *) echo "usage: $0 [--workdir DIR]" >&2; exit 1 ;;
    esac
done

src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest="$HOME/.claude/warp-resume"
settings="$HOME/.claude/settings.json"
bashrc="$HOME/.bashrc"
zshrc="${ZDOTDIR:-$HOME}/.zshrc"
login_shell=$(basename "${SHELL:-bash}")

command -v jq >/dev/null 2>&1 || { echo "jq is required (e.g. sudo apt install jq)" >&2; exit 1; }

mkdir -p "$dest/live"
install -m 755 "$src/hook.sh" "$dest/hook.sh"
install -m 644 "$src/resume.bash" "$src/resume.zsh" "$src/workdir.sh" "$dest/"
echo "copied scripts to $dest"

if [ -n "$workdir" ]; then
    mkdir -p "$workdir"
    workdir=$(cd "$workdir" && pwd -P)
    printf '%s\n' "$workdir" >"$dest/workdir"
    echo "claude typed in ~ now starts in $workdir (undo: rm $dest/workdir)"
fi

[ -f "$settings" ] || echo '{}' >"$settings"
if grep -q 'warp-resume/hook.sh' "$settings"; then
    echo "hooks already registered in $settings"
else
    cp "$settings" "$settings.bak-warp-resume"
    jq '
      .hooks.SessionStart = ((.hooks.SessionStart // []) +
        [{"matcher": "", "hooks": [{"type": "command", "command": "~/.claude/warp-resume/hook.sh start"}]}]) |
      .hooks.SessionEnd = ((.hooks.SessionEnd // []) +
        [{"matcher": "", "hooks": [{"type": "command", "command": "~/.claude/warp-resume/hook.sh end"}]}])
    ' "$settings.bak-warp-resume" >"$settings.tmp-warp-resume"
    mv "$settings.tmp-warp-resume" "$settings"
    echo "registered hooks in $settings (backup: $settings.bak-warp-resume)"
fi

# add_to_rc RCFILE SCRIPT
add_to_rc() {
    if [ -f "$1" ] && grep -q "warp-resume/$2" "$1"; then
        echo "$1 already sources $2"
        return
    fi
    if [ -f "$1" ]; then cp "$1" "$1.bak-warp-resume"; fi
    cat >>"$1" <<RC

# Warp: resume the Claude Code session that was running in this tab when Warp was closed
[ -f ~/.claude/warp-resume/$2 ] && . ~/.claude/warp-resume/$2
RC
    echo "added $2 to $1"
}
if [ -f "$zshrc" ] || [ "$login_shell" = zsh ]; then add_to_rc "$zshrc" resume.zsh; fi
if [ -f "$bashrc" ] || [ "$login_shell" != zsh ]; then add_to_rc "$bashrc" resume.bash; fi

echo "done. Claude Code sessions started from now on are resumed after Warp restarts."
