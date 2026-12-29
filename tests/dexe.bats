#!/usr/bin/env bats

load test_helper

@test "display_help lists usage and keybindings" {
    run display_help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage: dexe"* ]]
    [[ "$output" == *"Ctrl-v"* ]]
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
    PASSTHROUG_ARGS=""
    run select_executable
    [ "$status" -eq 0 ]
    [ -f "$TEST_TMPDIR/fzf_args.txt" ]
    grep -q -- '--preview2=' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--bind=ctrl-v:toggle-preview2' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--popup=' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--bind=ctrl-o:become(' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- 'selected-hl:reverse' "$TEST_TMPDIR/fzf_args.txt"
}

@test "select_executable falls back cleanly on fzf < 0.77 and disables become with wait flag" {
    make_stub_fzf "0.50.0"
    WAIT_BEFORE_EXIT=1
    PASSTHROUG_ARGS=""
    run select_executable
    [ "$status" -eq 0 ]
    ! grep -q -- '--preview2=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- '--popup=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- 'ctrl-o:become' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- 'selected-hl:reverse' "$TEST_TMPDIR/fzf_args.txt"
    grep -q -- '--color=hl:reverse,hl+:bold:reverse' "$TEST_TMPDIR/fzf_args.txt"
}

@test "select_executable disables ctrl-o become when --wait-before-exit is set on 0.77+" {
    make_stub_fzf "0.77.0"
    WAIT_BEFORE_EXIT=1
    PASSTHROUG_ARGS=""
    run select_executable
    [ "$status" -eq 0 ]
    grep -q -- '--preview2=' "$TEST_TMPDIR/fzf_args.txt"
    ! grep -q -- 'ctrl-o:become' "$TEST_TMPDIR/fzf_args.txt"
}
