#!/usr/bin/env bats
# ccbar test suite. Run with: bats test/
#
# These cover the producer/consumer logic without needing a real window
# manager: the workspace resolver is stubbed via a fake $CCBAR_ROOT, and live
# sessions use $$ (the test process) so the /proc liveness checks pass.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    export CCBAR_CACHE="$BATS_TEST_TMPDIR/cache"
    mkdir -p "$CCBAR_CACHE/agents/icons"

    # Fake repo root whose only job is to provide a stub resolver.
    export CCBAR_ROOT="$BATS_TEST_TMPDIR/root"
    mkdir -p "$CCBAR_ROOT/lib/workspace-resolver"
}

# Write a stub resolver mapping the current test PID ($$) to workspace 1.
stub_resolver() {
    cat > "$CCBAR_ROOT/lib/workspace-resolver/detect.sh" <<EOF
#!/usr/bin/env bash
$*
EOF
    chmod +x "$CCBAR_ROOT/lib/workspace-resolver/detect.sh"
}

@test "usage-tap normalizes statusLine JSON into the cache" {
    echo '{"rate_limits":{"five_hour":{"used_percentage":42.7}},"extra":"ignored"}' \
        | bash "$REPO/core/usage-tap.sh"
    run jq -r '.rate_limits.five_hour.used_percentage' "$CCBAR_CACHE/usage.json"
    [ "$status" -eq 0 ]
    [ "$output" = "42.7" ]
    run jq -e 'has("captured_at") and (.extra | not)' "$CCBAR_CACHE/usage.json"
    [ "$status" -eq 0 ]
}

@test "resolve_terminal_pid finds an ancestor matching CCBAR_TERMINALS" {
    . "$REPO/lib/common.sh"
    CCBAR_TERMINALS="bash" run ccbar_resolve_terminal_pid
    [ "$status" -eq 0 ]
    [[ "$output" =~ ^[0-9]+$ ]]
}

@test "state.sh writes a namespaced state file" {
    # state.sh self-locates its root; point it at the real repo (the setup's
    # fake CCBAR_ROOT only carries a stub resolver, no lib/common.sh).
    CCBAR_ROOT="$REPO" CCBAR_TERMINALS="bash" bash "$REPO/core/state.sh" working </dev/null
    run bash -c "cat $CCBAR_CACHE/agents/[0-9]* 2>/dev/null"
    [ "$status" -eq 0 ]
    [[ "$output" == working* ]]
}

@test "workspace_states maps a live session to its workspace" {
    . "$REPO/lib/common.sh"
    stub_resolver "printf '%s\t3\n' $$"
    printf 'working\t%s\n' "$(date +%s)" > "$CCBAR_CACHE/agents/$$"
    run ccbar_workspace_states
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '3\tworking\t')" ]
}

@test "workspace_states derives idle from a stale done" {
    . "$REPO/lib/common.sh"
    stub_resolver "printf '%s\t2\n' $$"
    printf 'done\t%s\n' "$(( $(date +%s) - 700 ))" > "$CCBAR_CACHE/agents/$$"
    CCBAR_IDLE_AFTER=600 run ccbar_workspace_states
    [[ "$output" == 2$'\t'idle* ]]
}

@test "workspace_states collapses same-workspace sessions by priority" {
    . "$REPO/lib/common.sh"
    # Two live PIDs on workspace 5: working + blocked -> blocked wins.
    stub_resolver "printf '%s\t5\n%s\t5\n' $$ $PPID"
    printf 'working\t%s\n' "$(date +%s)" > "$CCBAR_CACHE/agents/$$"
    printf 'blocked\t%s\n' "$(date +%s)" > "$CCBAR_CACHE/agents/$PPID"
    run ccbar_workspace_states
    [ "${#lines[@]}" -eq 1 ]   # collapsed to one line
    [[ "$output" == 5$'\t'blocked* ]]
}

@test "workspace_states reaps state files for dead PIDs" {
    . "$REPO/lib/common.sh"
    stub_resolver "true"
    printf 'working\t%s\n' "$(date +%s)" > "$CCBAR_CACHE/agents/999999999"
    run ccbar_workspace_states
    [ "$output" = "" ]
    [ ! -f "$CCBAR_CACHE/agents/999999999" ]   # reaped
}

@test "waybar usage emits valid JSON with the right severity class" {
    echo '{"rate_limits":{"five_hour":{"used_percentage":88}}}' | bash "$REPO/core/usage-tap.sh"
    run bash "$REPO/renderers/waybar/usage.sh"
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.class == "high" and .percentage == 88' >/dev/null
}

@test "waybar usage handles a missing cache gracefully" {
    rm -f "$CCBAR_CACHE/usage.json"
    run bash "$REPO/renderers/waybar/usage.sh"
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.text == "claude --"' >/dev/null
}

@test "polybar usage renders a percentage" {
    echo '{"rate_limits":{"five_hour":{"used_percentage":50}}}' | bash "$REPO/core/usage-tap.sh"
    run bash "$REPO/renderers/polybar/usage.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"50%"* ]]
}
