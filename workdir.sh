# Sourced by resume.bash and resume.zsh (bash and zsh).
#
# Claude Code never remembers the "trust this folder" answer for the home
# directory, so sessions started in ~ ask again every time. When
# ~/.claude/warp-resume/workdir names a directory, a plain `claude` typed in ~
# starts there instead. `claude` with arguments, and `claude` in any other
# directory, are left alone.
#   turn off:  rm ~/.claude/warp-resume/workdir

function claude {
    local tab_dir work_dir='' rc
    tab_dir=$(pwd -P)
    if [[ $# -eq 0 && -z $CLAUDECODE && -r $HOME/.claude/warp-resume/workdir ]] &&
        [[ $tab_dir == "$(builtin cd "$HOME" && pwd -P)" ]]; then
        IFS= read -r work_dir <"$HOME/.claude/warp-resume/workdir"
    fi
    if [[ -z $work_dir ]] || ! command mkdir -p -- "$work_dir" || ! builtin cd "$work_dir"; then
        command claude "$@"
        return
    fi
    # Warp restores this tab in the directory of its last prompt, not in
    # work_dir; hook.sh records it so that the session finds its tab again.
    CLAUDE_WARP_TAB_DIR=$tab_dir command claude
    rc=$?
    builtin cd "$tab_dir"
    return $rc
}
