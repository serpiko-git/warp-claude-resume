# Sourced from ~/.zshrc in Warp tabs. The zsh counterpart of resume.bash.
#
# At the first prompt of a new Warp shell, if a Claude Code session was left
# behind in this directory by a Warp that is no longer running, run
# `claude --resume <id>` in this tab. The markers are written by hook.sh.
#   turn off:  touch ~/.claude/warp-resume/disabled
#   history:   ~/.claude/warp-resume/log

__claude_warp_resume() {
    # Runs once, at the first prompt after Warp's bootstrap has finished. A flag
    # is used because zsh is iterating over precmd_functions at this point.
    [[ -z $__claude_warp_resume_done ]] || return 0
    [[ -n $WARP_BOOTSTRAPPED && -n $WARP_SESSION_ID ]] || return 0
    typeset -g __claude_warp_resume_done=1

    emulate -L zsh
    local dir=$HOME/.claude/warp-resume
    [[ -e $dir/disabled ]] && return 0
    (( $+functions[warp_precmd] && $+functions[warp_send_json_message] )) || return 0
    (( $+commands[claude] )) || return 0

    local m pid sid cwd boot warp p same now_boot warp_now='' here resume='' tab comm
    local exact=() other=()
    read -r now_boot </proc/sys/kernel/random/boot_id
    here=$(pwd -P)
    for m in "$dir"/live/*(N.); do
        pid=${m:t}
        [[ $pid == <-> ]] || continue
        sid='' cwd='' boot='' warp='' tab=''
        { read -r sid; read -r cwd; read -r boot; read -r warp; read -r tab; } 2>/dev/null <"$m"
        # Still running: not ours to resume.
        comm=''
        [[ -r /proc/$pid/comm ]] && comm=$(</proc/$pid/comm)
        [[ $boot == "$now_boot" && $comm == claude ]] && continue
        if [[ ! $sid =~ '^[0-9a-f-]{36}$' || -n $(command find "$m" -mtime +14 2>/dev/null) ]]; then
            command rm -f -- "$m"
            continue
        fi
        # Left by the Warp that is running now? Then its tab was closed on
        # purpose, so forget it instead of bringing it back in another tab.
        if [[ -z $warp_now ]]; then
            warp_now=" $(/mnt/c/Windows/System32/tasklist.exe /FI 'IMAGENAME eq warp.exe' /FO CSV /NH 2>/dev/null </dev/null |
                command awk -F'"' '$4 ~ /^[0-9]+$/ {printf "%s ", $4}')"
        fi
        same=''
        if [[ $boot == "$now_boot" ]]; then
            for p in ${=warp}; do [[ $warp_now == *" $p "* ]] && same=1; done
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

    # Tell Warp a command is running, as if it had been typed into its input.
    # Warp's own precmd hook, which runs after this function, ends the block.
    warp_precmd
    warp_send_json_message "{\"hook\": \"Preexec\", \"value\": {\"command\": \"claude --resume $resume\", \"session_id\": $WARP_SESSION_ID}}"
    (( $+functions[warp_maybe_send_reset_grid_osc] )) && warp_maybe_send_reset_grid_osc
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

if [[ -o interactive && $TERM_PROGRAM == WarpTerminal && -z $CLAUDECODE ]]; then
    precmd_functions+=(__claude_warp_resume)
fi
