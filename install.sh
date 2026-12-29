#!/bin/bash
# Installs warp-claude-resume for the current user:
#   - copies hook.sh and resume.bash to ~/.claude/warp-resume/
#   - registers the SessionStart/SessionEnd hooks in ~/.claude/settings.json
#   - sources resume.bash from ~/.bashrc
# Safe to run again; it only adds what is missing.
set -euo pipefail

src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest="$HOME/.claude/warp-resume"
settings="$HOME/.claude/settings.json"
bashrc="$HOME/.bashrc"

command -v jq >/dev/null 2>&1 || { echo "jq is required (e.g. sudo apt install jq)" >&2; exit 1; }

mkdir -p "$dest/live"
install -m 755 "$src/hook.sh" "$dest/hook.sh"
install -m 644 "$src/resume.bash" "$dest/resume.bash"
echo "copied scripts to $dest"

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

if [ -f "$bashrc" ] && grep -q 'warp-resume/resume.bash' "$bashrc"; then
    echo "$bashrc already sources resume.bash"
else
    [ -f "$bashrc" ] && cp "$bashrc" "$bashrc.bak-warp-resume"
    cat >>"$bashrc" <<'EOF'

# Warp: resume the Claude Code session that was running in this tab when Warp was closed
[ -f ~/.claude/warp-resume/resume.bash ] && . ~/.claude/warp-resume/resume.bash
EOF
    echo "added resume.bash to $bashrc"
fi

echo "done. Claude Code sessions started from now on are resumed after Warp restarts."
