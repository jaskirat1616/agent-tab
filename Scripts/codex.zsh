# Loaded by interactive zsh. Keep Codex in the foreground with its original terminal.
function codex() {
    local island_app="$HOME/Applications/Agent Tab.app"
    if [[ -t 0 && -t 1 && -z ${SSH_CONNECTION:-} && ${AGENT_TAB_CODEX:-${CODEX_STATUS_ISLAND:-1}} != 0 && -d "$island_app" ]]; then
        case "${1:-}" in
            --help|-h|--version|-V|help|completion|login|logout|mcp|plugin|features|doctor|app|app-server|remote-control|update|sandbox|debug|exec-server|archive|unarchive|delete|apply|migrate-rollouts|migrate-nfs-db) ;;
            *) /usr/bin/open -g -a "$island_app" >/dev/null 2>&1 || true ;;
        esac
    fi
    command codex "$@"
}

# Commands remain in their original terminal, with an independent record per launch.
function _agent_tab_run_cli() {
    local tool="$1"
    shift
    local executable
    executable=$(whence -p -- "$tool") || return 127
    if [[ ! -t 0 || ! -t 1 || -n ${SSH_CONNECTION:-} || ${AGENT_TAB_TRACKING:-1} == 0 || ! -x "$HOME/.local/bin/agent-tab" ]]; then
        "$executable" "$@"
        return
    fi
    case "${1:-}" in
        --help|-h|--version|-v|-V|help|version|login|logout|auth|update|upgrade|uninstall|config|doctor)
            "$executable" "$@"
            ;;
        *)
            "$HOME/.local/bin/agent-tab" run -- "$executable" "$@"
            ;;
    esac
}

for _agent_tab_name in claude devin gemini opencode cursor-agent qwen copilot amp aider crush pi droid antigravity agy; do
    if (( ! $+aliases[$_agent_tab_name] && ! $+functions[$_agent_tab_name] )); then
        functions[$_agent_tab_name]="_agent_tab_run_cli $_agent_tab_name \"\$@\""
    fi
done
unset _agent_tab_name
