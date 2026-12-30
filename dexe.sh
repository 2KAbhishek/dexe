#!/usr/bin/env bash
# shellcheck disable=SC2086
# shellcheck disable=SC2294

BORDER_LABEL=" dexe: the exe launcher "
FZF_VERSION=""

detect_fzf_version() {
    [ -n "$FZF_VERSION" ] && return 0
    FZF_VERSION="$(fzf --version 2>/dev/null | awk '{print $1}')"
    [ -n "$FZF_VERSION" ] || FZF_VERSION="0.0.0"
}

fzf_at_least() {
    local required="$1"
    detect_fzf_version
    [[ "$(printf '%s\n%s\n' "$required" "$FZF_VERSION" | sort -V | head -n1)" == "$required" ]]
}

fzf_has_user_color() {
    if [[ "${FZF_DEFAULT_OPTS:-}" == *--color* ]]; then
        return 0
    fi
    if [[ -n "${FZF_DEFAULT_OPTS_FILE:-}" && -f "$FZF_DEFAULT_OPTS_FILE" ]] && grep -q -- '--color' "$FZF_DEFAULT_OPTS_FILE" 2>/dev/null; then
        return 0
    fi
    return 1
}

display_help() {
    cat <<EOF
dexe: Execute and Launch CLI Tools 🚀✨

Usage: dexe [optional pass-through args]

Options:
  --wait-before-exit   Wait for input before exiting
  -h, --help           Display this help menu

Examples:
  dexe README.md       Run selected command with README.md
  dexe --verbose       Run selected command with --verbose flag

Keybindings (in interactive mode):
  Enter                Run selected command
  Ctrl-v               Toggle secondary preview (fzf 0.77+)
  Ctrl-e               Edit executable script in \$EDITOR
  Ctrl-o               Run command via become (when not using --wait-before-exit)
  Ctrl-p / Ctrl-n      Previous / next search history entry
EOF
}

check_command() {
    if ! command -v "$1" &>/dev/null; then
        echo "Error: The $1 command is not available. Make sure it is installed."
        exit 1
    fi
}

ensure_interactive_shell() {
    if [[ $- != *i* ]]; then
        exec bash -i "$0" "$@"
    fi
}

select_executable() {
    local exe_check="-executable"
    if [[ "$OSTYPE" == "darwin"* ]]; then
        exe_check="-perm +111"
    fi

    IFS=: read -ra DIRS <<<"$PATH"
    exe_list=$(find "${DIRS[@]}" -maxdepth 1 $exe_check \( -type f -o -type l \) 2>/dev/null | awk -F/ '{print $NF}')
    alias_list=$(compgen -a)
    function_list=$(compgen -A function)
    all_items=$(sort -u <(echo -e "$exe_list\n$alias_list\n$function_list"))

    local history_dir="${XDG_STATE_HOME:-$HOME/.local/state}/dexe"
    local history_file="$history_dir/history"
    mkdir -p "$history_dir" 2>/dev/null || true

    local preview_cmd='sh -c '\''run_cmd() { if command -v timeout >/dev/null 2>&1; then timeout 1 "$@"; else "$@"; fi; }; ( run_cmd "$1" --help || run_cmd man -P cat "$1" || command -v "$1" ) 2>/dev/null | head -n 200'\'' _ {1}'
    local preview2_cmd='sh -c '\''loc=$(command -v "$1" 2>/dev/null); if [ -n "$loc" ]; then printf "\033[1;36mPath:\033[0m %s\n" "$loc"; else printf "\033[1;33mType:\033[0m shell alias or function\n"; fi; echo; run_cmd() { if command -v timeout >/dev/null 2>&1; then timeout 1 "$@"; else "$@"; fi; }; if command -v tldr >/dev/null 2>&1; then run_cmd tldr --color=always "$1" 2>/dev/null || run_cmd whatis "$1" 2>/dev/null; else run_cmd whatis "$1" 2>/dev/null; fi'\'' _ {1}'
    local edit_bind='ctrl-e:execute(p=$(command -v {1} 2>/dev/null); [ -n "$p" ] && [ -f "$p" ] && ${EDITOR:-nvim} "$p" < /dev/tty > /dev/tty 2>&1)'

    local -a fzf_args=(
        --border-label "$BORDER_LABEL"
        --height=~60%
        --layout=reverse
        "--tiebreak=begin,length"
        --history="$history_file"
        --preview="$preview_cmd"
        --preview-window='right:65%:wrap:border-rounded'
        --bind="$edit_bind"
    )

    if fzf_at_least "0.77.0"; then
        if ! fzf_has_user_color; then
            fzf_args+=("--color=hl:reverse,hl+:bold:reverse,selected-hl:reverse")
        fi
        local footer_line1='󰌑  run · ^e  edit'
        if [[ -z "${WAIT_BEFORE_EXIT:-}" ]]; then
            footer_line1='󰌑  run · ^o 󰆍 exec · ^e  edit'
        fi
        local footer_text="${footer_line1}"$'\n''^v  pane · ^p/^n 󰋚 hist · Esc 󰗼 quit'
        fzf_args+=(
            --highlight-line
            --list-border=rounded
            --preview-label='  Help '
            --ghost='Launch executable, alias, or function...'
            --popup='center,80%,65%'
            --bind='focus:bg-transform-preview-label:p=$(command -v {1} 2>/dev/null); if [ -n "$p" ]; then printf "  %s " "$p"; else printf "  alias/fn "; fi'
            --footer-border=inline
            --footer="$footer_text"
            --preview2="$preview2_cmd"
            --preview2-window='35%:wrap:border-rounded'
            --preview2-label='  Location & Examples '
            --bind='ctrl-v:toggle-preview2'
        )
        if [[ -z "${WAIT_BEFORE_EXIT:-}" ]]; then
            fzf_args+=(--expect=ctrl-o)
        fi
    elif ! fzf_has_user_color; then
        fzf_args+=("--color=hl:reverse,hl+:bold:reverse")
    fi

    echo "$all_items" | fzf "${fzf_args[@]}"
}

main() {
    check_command "fzf"
    ensure_interactive_shell "$@"

    local -a PASSTHROUG_ARGS=()
    case "${1:-}" in
    "-h" | "--help")
        display_help
        exit 0
        ;;
    "--wait-before-exit")
        WAIT_BEFORE_EXIT=1
        shift
        PASSTHROUG_ARGS=("$@")
        ;;
    *) PASSTHROUG_ARGS=("$@") ;;
    esac

    local selection key="" executable=""
    selection=$(select_executable) || exit 1
    local -a sel_lines=()
    mapfile -t sel_lines <<<"$selection"
    if [ "${#sel_lines[@]}" -ge 2 ]; then
        key="${sel_lines[0]}"
        executable="${sel_lines[1]}"
    else
        executable="${sel_lines[0]:-}"
    fi

    if [ -n "$executable" ]; then
        if [ "$key" = "ctrl-o" ] && [[ "$(type -t "$executable")" == "file" ]]; then
            exec "$executable" "${PASSTHROUG_ARGS[@]}"
        elif [[ "$(type -t "$executable")" == "alias" ]]; then
            shopt -s expand_aliases
            eval "$executable" '"${PASSTHROUG_ARGS[@]}"'
        else
            "$executable" "${PASSTHROUG_ARGS[@]}"
        fi
    else
        exit 1
    fi

    if [[ -n "${WAIT_BEFORE_EXIT:-}" ]]; then
        read -r -p "Press enter to continue..."
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
