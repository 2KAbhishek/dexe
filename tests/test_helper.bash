#!/usr/bin/env bash

setup() {
    export TEST_TMPDIR
    TEST_TMPDIR="$(mktemp -d)"
    export XDG_STATE_HOME="$TEST_TMPDIR/state"
    export FZF_DEFAULT_OPTS=""
    export FZF_DEFAULT_OPTS_FILE=""
    export DEXE_SCRIPT="$BATS_TEST_DIRNAME/../dexe.sh"
    # shellcheck source=/dev/null
    source "$DEXE_SCRIPT"
    FZF_VERSION=""
}

teardown() {
    rm -rf "$TEST_TMPDIR"
}

make_stub_fzf() {
    local version="$1"
    mkdir -p "$TEST_TMPDIR/bin"
    cat >"$TEST_TMPDIR/bin/fzf" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
    echo "$version (stub)"
    exit 0
fi
printf '%s\n' "\$@" >"$TEST_TMPDIR/fzf_args.txt"
cat >/dev/null
echo "echo"
EOF
    chmod +x "$TEST_TMPDIR/bin/fzf"
    export PATH="$TEST_TMPDIR/bin:$PATH"
}
