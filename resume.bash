# Sourced from ~/.bashrc in Warp tabs.
#
# When Warp is closed, the Claude Code sessions running in its tabs die, and
# Warp only restores the tabs. This resumes those sessions: at the first prompt
# of a new Warp shell, if a session was left behind in this directory by a Warp
# that is no longer running, it runs `claude --resume <id>` in this tab.
#
# The markers are written by hook.sh (SessionStart/SessionEnd hooks).
#   turn off:  touch ~/.claude/warp-resume/disabled
#   history:   ~/.claude/warp-resume/log

__claude_warp_resume() {
    # Runs once, at the first prompt.
    local f kept=()
    for f in "${precmd_functions[@]}"; do
        [[ $f == __claude_warp_resume ]] || kept+=("$f")
    done
    precmd_functions=("${kept[@]}")

    local dir=$HOME/.claude/warp-resume
    [[ -e $dir/disabled ]] && return 0
    # Needs Warp's own shell hooks, which exist once its bootstrap has finished.
    [[ -n $WARP_BOOTSTRAPPED && -n $WARP_SESSION_ID ]] || return 0
    declare -F warp_precmd warp_send_json_message >/dev/null || return 0
    command -v claude >/dev/null 2>&1 || return 0

    local m pid sid cwd boot warp p same now_boot warp_now='' here resume='' tab
    local exact=() other=()
    read -r now_boot </proc/sys/kernel/random/boot_id
    here=$(pwd -P)
    for m in "$dir"/live/*; do
        pid=${m##*/}
        [[ -f $m && $pid =~ ^[0-9]+$ ]] || continue
        sid='' cwd='' boot='' warp='' tab=''
        { read -r sid; read -r cwd; read -r boot; read -r warp; read -r tab; } <"$m"
        # Still running: not ours to resume.
        if [[ $boot == "$now_boot" && -r /proc/$pid/comm && $(</proc/$pid/comm) == claude ]]; then
            continue
        fi
        if [[ ! $sid =~ ^[0-9a-f-]{36}$ || -n $(find "$m" -mtime +14 2>/dev/null) ]]; then
            command rm -f -- "$m"
            continue
        fi
        # Was it left by the Warp that is running now? Then its tab was closed
        # on purpose, so forget it instead of bringing it back in another tab.
        if [[ -z $warp_now ]]; then
            warp_now=" $(/mnt/c/Windows/System32/tasklist.exe /FI 'IMAGENAME eq warp.exe' /FO CSV /NH 2>/dev/null |
                awk -F'"' '$4 ~ /^[0-9]+$/ {printf "%s ", $4}')"
        fi
        same=''
        if [[ $boot == "$now_boot" ]]; then
            for p in $warp; do [[ $warp_now == *" $p "* ]] && same=1; done
        fi
        if [[ -n $same ]]; then
            command rm -f -- "$m"
            printf '%s drop pid=%s session=%s tab-closed\n' "$(date '+%F %T')" "$pid" "$sid" >>"$dir/log"
            continue
        fi
        # A marker of this tab's directory comes first. One whose session ran
        # here but whose tab was elsewhere (see workdir.sh) is second choice.
        [[ -d $cwd ]] || continue
        if [[ ${tab:-$cwd} == "$here" ]]; then
            exact+=("$m")
        elif [[ $cwd == "$here" ]]; then
            other+=("$m")
        fi
    done
    for m in "${exact[@]}" "${other[@]}"; do
        # Several tabs start at once; the rename lets only one of them win.
        if command mv -- "$m" "$m.claimed.$$" 2>/dev/null; then
            { read -r resume; read -r cwd; } <"$m.claimed.$$"
            command rm -f -- "$m.claimed.$$"
            break
        fi
    done
    [[ -n $resume ]] || return 0
    printf '%s resume session=%s cwd=%s\n' "$(date '+%F %T')" "$resume" "$cwd" >>"$dir/log"

    # Warp shows a program as a running command only after a Preexec message,
    # which normally comes from a command typed into its input. Send the same
    # messages here so that Claude gets the tab like any other command; Warp's
    # own precmd hook, which runs after this function, ends the block.
    warp_precmd
    warp_send_json_message "{\"hook\": \"Preexec\", \"value\": {\"command\": \"claude --resume $resume\", \"session_id\": $WARP_SESSION_ID}}"
    declare -F warp_maybe_send_reset_grid_osc >/dev/null && warp_maybe_send_reset_grid_osc
    # Anything Warp wrote to the shell in the meantime must not land in Claude's prompt.
    local junk
    while IFS= read -r -s -t 0.2 junk; do
        printf '%s drained %q\n' "$(date '+%F %T')" "$junk" >>"$dir/log"
    done
    if [[ $cwd == "$here" ]]; then
        command claude --resume "$resume"
    elif builtin cd "$cwd"; then
        CLAUDE_WARP_TAB_DIR=$here command claude --resume "$resume"
        builtin cd "$here"
    fi
}

[[ -r ~/.claude/warp-resume/workdir.sh ]] && . ~/.claude/warp-resume/workdir.sh

if [[ $- == *i* && $TERM_PROGRAM == WarpTerminal && -z $CLAUDECODE ]]; then
    precmd_functions+=(__claude_warp_resume)
fi
