#!/usr/bin/env bats

load test_helper

@test "display_help lists usage and keybindings" {
    run display_help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage: dexe"* ]]
    [[ "$output" != *"Ctrl-v"* ]]
    [[ "$output" == *"Ctrl-e"* ]]
    [[ "$output" == *"Ctrl-o"* ]]
}

@test "fzf_at_least compares versions accurately" {
    FZF_VERSION="0.77.0"
    run fzf_at_least "0.77.0"
    [ "$status" -eq 0 ]

    run fzf_at_least "0.78.0"
    [ "$status" -ne 0 ]

    FZF_VERSION="0.60.0"
    run fzf_at_least "0.77.0"
    [ "$status" -ne 0 ]
}

@test "fzf_has_user_color checks FZF_DEFAULT_OPTS and FZF_DEFAULT_OPTS_FILE" {
    run fzf_has_user_color
    [ "$status" -ne 0 ]

    FZF_DEFAULT_OPTS="--layout=reverse"
    run fzf_has_user_color
    [ "$status" -ne 0 ]

    FZF_DEFAULT_OPTS="--color=hl:148"
    run fzf_has_user_color
    [ "$status" -eq 0 ]

    FZF_DEFAULT_OPTS=""
    local cfg="$TEST_TMPDIR/fzfrc"
    echo "--color=hl:yellow" >"$cfg"
    FZF_DEFAULT_OPTS_FILE="$cfg"
    run fzf_has_user_color
    [ "$status" -eq 0 ]
}

@test "select_executable passes modern flags on fzf 0.77+" {
    make_stub_fzf "0.77.0"
    WAIT_BEFORE_EXIT=""
    run select_executable
    [ "$status" -eq 0 ]
    [ -f "$TEST_TMPDIR/fzf_args.txt" ]
    grep -q -- '--highlight-line' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--list-border=rounded' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--preview2=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- 'ctrl-v:toggle-preview2' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--popup=' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--expect=ctrl-o' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- 'ctrl-o:become' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- 'selected-hl:reverse' "$TEST_TMPDIR/fzf_args.txt"
}

@test "select_executable falls back cleanly on fzf < 0.77 and disables become with wait flag" {
    make_stub_fzf "0.50.0"
    WAIT_BEFORE_EXIT=1
    run select_executable
    [ "$status" -eq 0 ]
    ! grep -q -- '--highlight-line' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--preview-label=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--preview2=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--popup=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--expect=ctrl-o' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- 'selected-hl:reverse' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--color=hl:reverse,hl+:bold:reverse' "$TEST_TMPDIR/fzf_args.txt"
}

@test "select_executable disables ctrl-o expect when --wait-before-exit is set on 0.77+" {
    make_stub_fzf "0.77.0"
    WAIT_BEFORE_EXIT=1
    run select_executable
    [ "$status" -eq 0 ]
    grep -q -- '--popup=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--preview2=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--expect=ctrl-o' "$TEST_TMPDIR/fzf_args.txt"
}

@test "check_command succeeds for existing command and exits 1 for missing command" {
    run check_command "bash"
    [ "$status" -eq 0 ]

    run check_command "definitely_nonexistent_cmd_xyz_123"
    [ "$status" -eq 1 ]
    [[ "$output" == *"not available"* ]]
}

@test "main handles -h and --help without running fzf" {
    make_stub_fzf "0.77.0"
    ensure_interactive_shell() { :; }
    run main -h
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage: dexe"* ]]
    [ ! -f "$TEST_TMPDIR/fzf_args.txt" ]

    run main --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage: dexe"* ]]
}

@test "main executes selected command with pass-through args safely on enter and ctrl-o" {
    make_stub_fzf "0.77.0"
    ensure_interactive_shell() { :; }
    local marker="$TEST_TMPDIR/pwned"
    cat >"$TEST_TMPDIR/bin/fzf" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "--version" ]]; then
    echo "0.77.0 (stub)"
    exit 0
fi
cat >/dev/null
printf '%s\n%s\n' "${STUB_KEY:-}" "${STUB_CMD:-printf}"
EOF
    chmod +x "$TEST_TMPDIR/bin/fzf"

    run env STUB_KEY="" STUB_CMD="printf" bash -c 'source "$1"; ensure_interactive_shell() { :; }; main "%s|" "a)b" "hello world" "\$(touch $2)"' _ "$DEXE_SCRIPT" "$marker"
    [ "$status" -eq 0 ]
    [ "$output" = "a)b|hello world|\$(touch $marker)|" ]
    [ ! -e "$marker" ]

    run env STUB_KEY="ctrl-o" STUB_CMD="printf" bash -c 'source "$1"; ensure_interactive_shell() { :; }; main "%s|" "a)b" "hello world" "\$(touch $2)"' _ "$DEXE_SCRIPT" "$marker"
    [ "$status" -eq 0 ]
    [ "$output" = "a)b|hello world|\$(touch $marker)|" ]
    [ ! -e "$marker" ]

    run env STUB_KEY="ctrl-o" STUB_CMD="my_stub_fn" bash -c 'source "$1"; ensure_interactive_shell() { :; }; my_stub_fn() { printf "fn:%s\n" "$*"; }; main "ok"' _ "$DEXE_SCRIPT"
    [ "$status" -eq 0 ]
    [ "$output" = "fn:ok" ]
}

@test "main exits 1 when selection is empty/cancelled" {
    make_stub_fzf "0.77.0"
    ensure_interactive_shell() { :; }
    cat >"$TEST_TMPDIR/bin/fzf" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
    echo "0.77.0 (stub)"
    exit 0
fi
cat >/dev/null
echo ""
EOF
    chmod +x "$TEST_TMPDIR/bin/fzf"

    run main
    [ "$status" -eq 1 ]
}

@test "main --wait-before-exit executes command and waits for enter" {
    make_stub_fzf "0.77.0"
    cat >"$TEST_TMPDIR/bin/fzf" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
    echo "0.77.0 (stub)"
    exit 0
fi
cat >/dev/null
echo "echo"
EOF
    chmod +x "$TEST_TMPDIR/bin/fzf"

    run bash -c 'source "$1"; ensure_interactive_shell() { :; }; printf "\n" | main --wait-before-exit "done_msg"' _ "$DEXE_SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"done_msg"* ]]
}
