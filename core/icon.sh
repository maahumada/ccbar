#!/usr/bin/env bash
# ccbar — per-session topic-icon producer (optional, opt-in).
# Wired to the Claude Code UserPromptSubmit hook (async). Reads the hook JSON
# from stdin (prompt, cwd, session_id), gathers context (repo name + README
# excerpt + first prompt) and asks Haiku to classify the session into one of
# the labels below. The chosen Nerd Font glyph is cached so a renderer can
# show it on the workspace badge. See docs/cache-contract.md.
#
# Icon file: $CCBAR_CACHE/agents/icons/<terminal_pid> -> "<glyph>\t<session_id>"
#
# Cost model: exactly one tiny Haiku call per Claude Code session (the
# early-exit below makes every later prompt of the session free). If the
# call fails, no file is written, so the next prompt retries.
#
# PRIVACY: this feature sends the repo name, a README excerpt and your first
# prompt to the Haiku model, and spends your own Claude tokens. It is OPT-IN
# (wire the hook yourself) and can be turned off at runtime with
# CCBAR_DISABLE_ICONS=1. The state tracker (core/state.sh) works without it.

# Opt-out switch — leave the badge state-only, no LLM call.
[ "${CCBAR_DISABLE_ICONS:-0}" = "1" ] && { cat >/dev/null 2>&1; exit 0; }

# Re-entry guard: the inner `claude -p` below runs with the same user-level
# hooks; without this it would re-trigger this script (and the state one).
[ -n "$CCBAR_ICON_RUN" ] && { cat >/dev/null 2>&1; exit 0; }

# Locate the repo root (the dir containing lib/common.sh) and source helpers.
_ccbar_root() {
    local d; d=$(dirname "$(readlink -f "$1")")
    while [ "$d" != "/" ]; do
        [ -f "$d/lib/common.sh" ] && { printf '%s\n' "$d"; return 0; }
        d=$(dirname "$d")
    done
    return 1
}
CCBAR_ROOT="${CCBAR_ROOT:-$(_ccbar_root "$0")}" || { cat >/dev/null 2>&1; exit 0; }
# shellcheck source=lib/common.sh
. "$CCBAR_ROOT/lib/common.sh"

ICONDIR="$CCBAR_CACHE/agents/icons"

command -v jq >/dev/null 2>&1 || { cat >/dev/null 2>&1; exit 0; }

input=$(cat 2>/dev/null)
session_id=$(jq -r '.session_id // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
prompt=$(jq -r '.prompt // empty' <<<"$input")
[ -z "$session_id" ] && exit 0

term_pid=$(ccbar_resolve_terminal_pid) || exit 0

mkdir -p "$ICONDIR"
icon_file="$ICONDIR/$term_pid"

# Already resolved for this session -> free exit (the common case).
if [ -r "$icon_file" ]; then
    IFS=$'\t' read -r _ sess < "$icon_file"
    [ "$sess" = "$session_id" ] && exit 0
fi

# One in-flight resolution per terminal; stale locks (>120s) are reaped.
lock="$ICONDIR/.lock.$term_pid"
if ! mkdir "$lock" 2>/dev/null; then
    age=$(( $(date +%s) - $(stat -c %Y "$lock" 2>/dev/null || echo 0) ))
    [ "$age" -le 120 ] && exit 0
    rmdir "$lock" 2>/dev/null
    mkdir "$lock" 2>/dev/null || exit 0
fi
trap 'rmdir "$lock" 2>/dev/null' EXIT

# Label -> Nerd Font glyph (PUA literals; all verified present in Iosevka
# Nerd Font). This taxonomy is a sensible generic default — edit it freely to
# match the kinds of repos you work on, or remap glyphs to your taste. Haiku
# answers with a label; we never trust it to emit glyphs directly.
declare -A GLYPH=(
    [finance]=$''        # dollar
    [payments]=$''         # credit card
    [workflow]=$''  # sitemap/tree (step functions, workflows)
    [integration]=$''   # link (gateways, connectors, webhooks)
    [enterprise]=$''       # building (business / back-office apps)
    [automation]=$''           # android/robot (RPA, scrapers, chatbots)
    [ai]=$''            # magic wand (LLM agents, prompts, ML)
    [frontend]=$''      # react
    [web]=$''           # globe
    [demo]=$''          # play circle (demos comerciales, mocks visuales)
    [api]=$''           # code brackets
    [database]=$''      # database
    [data]=$''         # exchange arrows (ETL/pipelines)
    [analytics]=$''     # bar chart
    [infra]=$''         # server
    [cloud]=$''         # cloud
    [deploy]=$''        # rocket
    [messaging]=$''    # paper plane
    [testing]=$''       # flask
    [debug]=$''         # bug
    [security]=$''     # lock
    [docs]=$''          # book
    [monitoring]=$''     # tachometer
    [tooling]=$''       # gear
    [mobile]=$''        # mobile
    [migration]=$''     # refresh
    [generic]=$''      # terminal
)

# Context: repo name (git root if any), README excerpt, first prompt.
repo=""
root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)
[ -n "$root" ] && repo=$(basename "$root") || { root="$cwd"; repo=$(basename "$cwd"); }

readme=""
for f in "$root/README.md" "$root/README.rst" "$root/README"; do
    if [ -r "$f" ]; then readme=$(head -c 1500 "$f" 2>/dev/null); break; fi
done

CLAUDE_BIN=$(command -v claude || echo "$HOME/.local/bin/claude")
[ -x "$CLAUDE_BIN" ] || exit 0

llm_prompt="You are a classifier. Given the context of a software work session, reply with a SINGLE word: the label from the list that best represents what the project is about.

Possible labels:
finance (billing, invoicing, budgets, cost/FinOps, accounting, money handling)
payments (payment processing, transactions, checkout, top-ups, settlements)
workflow (state machines, orchestration, job/step pipelines, serverless workflows)
integration (third-party integrations, gateways, connectors, webhooks, proxies)
enterprise (business/back-office apps, ERP, internal platforms)
automation (bots, scrapers, RPA, browser automation, scheduled jobs)
ai (LLM agents, prompts, ML models, AI skills/tooling)
frontend (UI, React/Vue/Svelte, components, web dashboards)
web (public websites, landing pages, marketing, SEO)
demo (demos, mockups, proofs of concept, playgrounds)
api (backend APIs, endpoints, microservices, serverless functions)
database (databases, schemas, queries, ORMs, migrations of data)
data (data pipelines, ETL, Airflow/DAGs, data lake/warehouse, Spark)
analytics (product metrics, reporting, dashboards, data analysis)
infra (infrastructure, Kubernetes, Docker, Terraform, IaC)
cloud (cloud services AWS/GCP/Azure, serverless, account config)
deploy (CI/CD, releases, build/packaging, deployment pipelines)
messaging (queues, Kafka/SQS, events, notifications, email/SMS campaigns)
testing (tests, QA, coverage, test fixtures/mocks)
debug (bug fixing, hotfixes, troubleshooting, incidents)
security (auth, authorization, JWT, secrets, permissions, hardening)
docs (documentation, specs, guides, README, governance)
monitoring (observability, logs, alerting, metrics, tracing)
tooling (dotfiles, scripts, internal CLIs, local config, dev tooling)
mobile (mobile apps, iOS/Android)
migration (large refactors, framework/version upgrades, ports)
generic (anything else)

Repository: ${repo}

README (excerpt):
${readme:-\"(no README)\"}

User's first request in the session:
${prompt:0:500}

Priority rule: the label must identify the DOMAIN of the project (what the repo IS), not the one-off action of the request. Use action labels (debug, testing, deploy, migration, docs) only when the repo has no clear domain or the whole session is about that and nothing else. Example: fixing a bug in a scraping bot is 'automation', not 'debug'.

Reply with only the label, no explanation or punctuation."

# Neutral cwd so the one-shot doesn't load this repo's CLAUDE.md/context.
out=$(cd "$HOME" && CCBAR_ICON_RUN=1 timeout 60 "$CLAUDE_BIN" --model haiku -p "$llm_prompt" 2>/dev/null)
[ -z "$out" ] && exit 0   # call failed: leave no file so the next prompt retries

label=$(printf '%s' "$out" | tr '[:upper:]' '[:lower:]' | grep -oE '[a-z]+' | head -1)
glyph=${GLYPH[$label]:-${GLYPH[generic]}}

printf '%s\t%s\n' "$glyph" "$session_id" > "$icon_file"
exit 0
