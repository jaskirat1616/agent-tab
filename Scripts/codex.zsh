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
