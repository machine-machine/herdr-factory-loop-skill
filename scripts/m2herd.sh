#!/usr/bin/env bash
# m2herd.sh — the m2herd context-fabric engine.
#
# .m2herd/ is the per-repo context fabric for a Claude-Code main orchestrator: the folder
# holds the context, the orchestrator holds pointers. This script does the MECHANICAL work
# only — scaffold, append, refile, regenerate, distill — so the whole fabric stays
# reconstructible from disk alone. Judgment (what to note, when to refile or archive)
# stays with the orchestrator.
#
# Usage:
#   m2herd.sh boot    [--dir P] [--goal "…"]  # recommended entry point: init (if needed) + sync + resume + next
#                                             #   git-repo preflight: prints a colorful (non-fatal) warning if --dir is not a git repo
#   m2herd.sh init    [--dir P] [--goal "…"]  # scaffold .m2herd/ from templates/m2herd/, gitignore it
#   m2herd.sh status  [--dir P]               # render overview.json human-readably
#   m2herd.sh note    [--dir P] "text"        # append "- [<UTC ts>] text" to NOTES.md
#   m2herd.sh refile  [--dir P] --area A      # create/refresh context/A/ (+header), move live NOTES.md content into it, update overview.json
#   m2herd.sh resume  [--dir P]               # print RESUME.md + one line per area from overview.json
#   m2herd.sh resume --yolo [--dir P] [--session UUID] [--dry-run] # continue saved Codex orchestrator in this terminal
#   m2herd.sh sync    [--dir P] [--check]     # regenerate overview.json areas[] from the context/ tree; refresh RESUME.md skeleton
#                                             #   --check: report drift (missing areas, orphan entries) and exit 3 instead of repairing
#   m2herd.sh archive [--dir P] --area A      # distill context/A/context.md to header + <=10 summary lines, mark archived (deep/ untouched)
#   m2herd.sh gist    [--dir P] [--push]      # one-paragraph project gist; --push pipes it to $M2HERD_GIST_CMD if set
#   m2herd.sh next    [--dir P]               # self-prompting primitive: mechanical priority walk, prints exactly one "NEXT: " line
#                                             #   (drift → context budget ≥75% → steer → machineroom → coach intent → refile notes
#                                             #    → collect worker → failed worker → reap panes → open question → compare/dispatch)
#   m2herd.sh graph lint  [--dir P]           # validate .m2herd/graph.json (declared topology): one finding per line,
#                                             #   exit 0 valid / 2 invalid; prints the sentence form of every depends_on edge
#   m2herd.sh graph show  [--dir P]           # human render: topological levels, live state per node from overview.json
#                                             #   workers[], dependency lines, gate/human marked not-dispatchable (read-only)
#   m2herd.sh graph next  [--dir P]           # MACHINE surface: ready slice ids, one per line, nothing else
#                                             #   (empty + exit 0 = nothing ready; exit 2 = invalid/absent graph)
#   m2herd.sh evolve analyze  [--dir P] [--run <id|latest|current>]
#                                             # mechanical: read .m2herd/runs/<run-id>/, write signatures + skeleton
#                                             #   proposals under .m2herd/evolver/, plus runs/<run-id>/metrics.json
#                                             #   (durations, idle gaps, critical path); no LLM, no network; idempotent
#                                             #   folds APPLIED proposals to outcome fixed|missed when this run dispatched
#                                             #   their slice after the lesson was applied and ran it to done|failed
#   m2herd.sh evolve proposals [--dir P]      # list proposals: id, kind, risk, status, outcome
#   m2herd.sh evolve show <id> [--dir P]      # print a proposal file
#   m2herd.sh evolve apply <id> [--dir P] [--ack-repo]
#                                             # memory/policy: append lesson to LESSONS.md, mark applied
#                                             #   template: same, but target must be under .m2herd/
#                                             #   repo: never edits target; prints a branch/patch recommendation;
#                                             #   marks applied only with --ack-repo
#   m2herd.sh evolve reject <id> [--dir P]    # flip proposal status to rejected
#   m2herd.sh eval draft   --slice S --cmd C  # write candidate eval command to .m2herd/evals/draft/S/eval.json
#   m2herd.sh eval approve --slice S          # freeze draft eval into .m2herd/evals/approved/S/ with checksum + read-only file
#   m2herd.sh eval status  --slice S          # show draft/approved eval state
#   m2herd.sh prompt new|add|show|audit ...   # prompt optimiser: `new "<raw sentence>"` opens the four-question
#                                             #   interview, `add "<text>" [--as context|intent|constraint|correction]`
#                                             #   files a session delta as CONTEXT (verbatim fact) or as an INTENT
#                                             #   (instruction, decomposed), `classify "<text>"` prints kind<TAB>basis,
#                                             #   `audit` fails a prompt that has no external verifier / uses role
#                                             #   adjectives / has no invariant (exit 1)
#   m2herd.sh loop run --slice S --attempt-cmd C [--rounds N]
#                                             # run N isolated git-worktree attempts against approved eval S,
#                                             # score each round, keep best patch under .m2herd/loops/<run-id>/
#   m2herd.sh loop status [--run ID]          # render loop run summary
#   m2herd.sh loop promote --run ID           # apply the best patch to a clean current worktree
#   m2herd.sh triage "<intent>" [--files a,b] [--track T] [--id ID] [--dry-run]
#                                             # G0 of the factory pipeline: quick|standard|full + risk tier from a rule
#                                             #   table (scripts/m2herd-gate), recorded in .m2herd/factory/<id>/gates.jsonl
#   m2herd.sh gate status|record|approve ...  # gate verdicts per run: record design_review (G1 findings file + open
#                                             #   count), approve G1 with the human's words; status says who acts next
#   m2herd.sh room    [--dir P]               # the machineroom viewer in THIS terminal: Go TUI (m2herd-tui) when installed,
#                                             #   else the flicker-free bash watch — one command, always the best/latest viewer
#   m2herd.sh dashboard [--dir P] [--watch [--interval N]]
#                                             # tier-1 TUI: read-only render — header (drift dot, update line, ages), NEXT, areas,
#                                             #   workers, open questions, NOTES tail; tput colors on a tty, plain when piped; NEVER
#                                             #   writes to the fabric. --watch: flicker-free repaint loop (home-cursor redraw, no
#                                             #   clear) every N s (default 2), refreshing the self-update check every 10 min
#   m2herd.sh config list|get|set [--dir P] ... # read/write .m2herd/settings.json with defaults + validation
#   m2herd.sh doctor  [--dir P]               # "why is it not working": jq/git/herdr/symlinks/node/hooks/statusline-bridge/
#                                             #   .m2herd-drift/go checks — ok|warn|FAIL + one-line remedy; exit 1 iff any FAIL
#   m2herd.sh reap    [--dir P] [--dry-run]   # close herdr panes of FINISHED (done|failed) workers so idle claude/codex
#                                             #   sessions stop holding API connections — never $SELF, never a working pane
#   m2herd.sh self-update [--check|--auto]    # move the engine repo to the newest release tag (M2HERD_UPDATE_CHANNEL=release,
#                                             #   prereleases included; stable; main = ff-only pull). Forward only, refuses a dirty
#                                             #   or diverged tree. --check: only cache the state in ~/.cache/m2herd/update-status.
#                                             #   --auto: quiet, once per M2HERD_UPDATE_INTERVAL_HOURS (24), never fails, logs to
#                                             #   ~/.cache/m2herd/update.log; M2HERD_AUTO_UPDATE=0 opts out (SessionStart hook runs it)
#   m2herd.sh selftest                        # tmpdir end-to-end: init → note → refile → sync (+--check drift) → archive → gist →
#                                             #   next → graph lint/show/next → metrics.json; jq asserts
#
# --dir defaults to $PWD. Everything idempotent. jq required. overview.json writes are
# whole-file rewrites through jq (never sed patching).

set -euo pipefail

# ---------- arg parsing ------------------------------------------------------
CMD="${1:-help}"; shift || true
# Explicit native recovery is separate from the read-only resume report.
# Resolve symlinks here because installed m2herd points back into this scripts directory.
if [ "$CMD" = resume ]; then
  for resume_arg in "$@"; do
    if [ "$resume_arg" = --yolo ]; then
      resume_self="$0"
      while [ -L "$resume_self" ]; do
        resume_link="$(readlink "$resume_self")"
        case "$resume_link" in
          /*) resume_self="$resume_link" ;;
          *) resume_self="$(dirname "$resume_self")/$resume_link" ;;
        esac
      done
      exec python3 "$(dirname "$resume_self")/m2herd-resume.py" "$@"
    fi
  done
fi
# `evolve` is a subcommand group: the word right after it (analyze/proposals/
# show/apply/reject) is consumed here as EVOLVE_ACTION, same idiom as CMD itself.
EVOLVE_ACTION=""
if [ "$CMD" = "evolve" ]; then EVOLVE_ACTION="${1:-}"; shift || true; fi
# `graph` is the same idiom (lint/show/next). Only a non-flag word is consumed, so
# `graph --dir P` still reaches the usage line instead of eating the flag.
GRAPH_ACTION=""
if [ "$CMD" = "graph" ]; then
  case "${1:-}" in -*|"") : ;; *) GRAPH_ACTION="$1"; shift ;; esac
fi
EVAL_ACTION=""
if [ "$CMD" = "eval" ]; then
  case "${1:-}" in -*|"") : ;; *) EVAL_ACTION="$1"; shift ;; esac
fi
LOOP_ACTION=""
if [ "$CMD" = "loop" ]; then
  case "${1:-}" in -*|"") : ;; *) LOOP_ACTION="$1"; shift ;; esac
fi
CONFIG_ACTION=""; CONFIG_PATH=""; CONFIG_VALUE=""
PROMPT_ACTION=""; PROMPT_AS=""
DIR="$PWD"; GOAL=""; AREA=""; TEXT=""; CHECK=0; AUTO=0; PUSH=0; WATCH=0; INTERVAL=2; RUN=""; ACK_REPO=0; DRYRUN=0
SLICE=""; EVAL_CMD=""; ATTEMPT_CMD=""; ROUNDS=3
# `triage` and `gate` (the factory pipeline, docs/factory-v3.md) live in scripts/m2herd-gate; only
# --dir is taken here, every other argument passes through untouched.
GATE_ARGS=()
if [ "$CMD" = "triage" ] || [ "$CMD" = "gate" ]; then
  while [ $# -gt 0 ]; do
    case "$1" in --dir) DIR="$2"; shift 2 ;; *) GATE_ARGS+=("$1"); shift ;; esac
  done
fi
while [ $# -gt 0 ]; do
  case "$1" in
    --dir)   DIR="$2"; shift 2 ;;
    --dry-run) DRYRUN=1; shift ;;
    --goal)  GOAL="$2"; shift 2 ;;
    --area)  AREA="$2"; shift 2 ;;
    --check) CHECK=1; shift ;;
    --auto)  AUTO=1; shift ;;
    --push)  PUSH=1; shift ;;
    --watch) WATCH=1; shift ;;
    --interval) INTERVAL="$2"; shift 2 ;;
    --run)   RUN="$2"; shift 2 ;;
    --slice) SLICE="$2"; shift 2 ;;
    --cmd) EVAL_CMD="$2"; shift 2 ;;
    --attempt-cmd) ATTEMPT_CMD="$2"; shift 2 ;;
    --rounds) ROUNDS="$2"; shift 2 ;;
    --ack-repo) ACK_REPO=1; shift ;;
    --as)    PROMPT_AS="$2"; shift 2 ;;
    -h|--help) CMD="help"; shift ;;
    *)
      if [ "$CMD" = "prompt" ]; then
        if [ -z "$PROMPT_ACTION" ]; then PROMPT_ACTION="$1"; shift
        elif [ -z "$TEXT" ]; then TEXT="$1"; shift
        else TEXT="$TEXT $1"; shift; fi
      elif [ "$CMD" = "config" ]; then
        if [ -z "$CONFIG_ACTION" ]; then CONFIG_ACTION="$1"; shift
        elif [ -z "$CONFIG_PATH" ]; then CONFIG_PATH="$1"; shift
        elif [ -z "$CONFIG_VALUE" ]; then CONFIG_VALUE="$1"; shift
        else echo "unknown arg: $1" >&2; exit 2; fi
      elif [ -z "$TEXT" ]; then TEXT="$1"; shift
      else echo "unknown arg: $1" >&2; exit 2; fi ;;
  esac
done

# ---------- helpers ----------------------------------------------------------
MARKER='<!-- === M2HERD:LIVE === -->'
ts()       { date -u +%Y-%m-%dT%H:%M:%SZ; }
log()      { printf '  %s\n' "$*"; }
OV()       { echo "$DIR/.m2herd/overview.json"; }
SETTINGS(){ echo "$DIR/.m2herd/settings.json"; }
# Resolve through symlinks ($0 may be ~/.local/bin/m2herd → scripts/m2herd.sh);
# macOS has no readlink -f, so walk the link chain by hand.
resolve_link() {
  local p="$1" l
  while [ -L "$p" ]; do
    l="$(readlink "$p")"
    case "$l" in /*) p="$l" ;; *) p="$(dirname "$p")/$l" ;; esac
  done
  printf '%s' "$p"
}
self_path() { resolve_link "$0"; }
tmpl_dir() { cd "$(dirname "$(self_path)")/../templates/m2herd" 2>/dev/null && pwd; }
need_jq()  { command -v jq >/dev/null 2>&1 || { echo "m2herd.sh: jq is required" >&2; exit 1; }; }
resolve_dir() { DIR="$(cd "$DIR" 2>/dev/null && pwd)" || { echo "no such dir: $DIR" >&2; exit 1; }; need_jq; }
need_init(){ [ -f "$(OV)" ] || { echo "no .m2herd/ at $DIR (run: m2herd.sh init --dir $DIR)" >&2; exit 1; }; }
# VALIDATION convention (shared with m2herd-up.sh): tokens spliced into fabric
# paths (--area, --run, evolve proposal ids) must match ^[A-Za-z0-9][A-Za-z0-9._-]*$
# and never contain '..' — rejects path traversal and shell-hostile names.
validate_token() { # validate_token <label> <value>
  if [[ ! "$2" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || [[ "$2" == *..* ]]; then
    echo "invalid $1: '$2' (allowed: [A-Za-z0-9][A-Za-z0-9._-]*, no '..')" >&2; exit 2
  fi
}
# LOCKING convention (shared with m2herd-up.sh): every read-modify-write of a
# fabric file serializes on flock of "<file>.lock" (lock lives NEXT to the state
# file); tmp files are mktemp'd in the SAME directory as the target so the final
# mv is an atomic rename, and removed when the generator fails. Systems without
# flock (stock macOS) degrade to unlocked — same behavior as before.
with_lock() { # with_lock <lockfile> <cmd…>
  local lf="$1"; shift
  if command -v flock >/dev/null 2>&1; then ( flock 9; "$@" ) 9>"$lf"; else "$@"; fi
}
# whole-file overview.json rewrite through jq: ov_put [jq args…] '<filter>'
ov_put()   { with_lock "$(OV).lock" ov_put_locked "$@"; }
ov_put_locked() {
  local ov tmp; ov="$(OV)"
  tmp="$(mktemp "$(dirname "$ov")/.overview.XXXXXX")"
  if jq "$@" "$ov" > "$tmp"; then mv "$tmp" "$ov"; else rm -f "$tmp"; return 1; fi
}

settings_defaults_json() {
  jq -n '{
    schema_version: 1,
    _doc: ".m2herd/context/settings-ux/context.md",
    orchestrator: {agent: "claude", runner: "pane"},
    workers: {agent: "claude", runner: "pane", max: 3, base: "", model: "",
              settle_seconds: 2, wait_timeout_minutes: 30},
    routing: []
  }'
}

# settings_get <jq-path> <default>
# Internal primitive for shell callers: absent file/field or invalid JSON returns
# the caller default and never terminates the process.
settings_get() {
  local path="${1:?settings_get needs a jq path}" default="${2:-}" f
  f="$(SETTINGS)"
  if [ ! -f "$f" ]; then printf '%s\n' "$default"; return 0; fi
  jq -er --arg default "$default" "$path // \$default" "$f" 2>/dev/null || printf '%s\n' "$default"
}

settings_effective_json() {
  local f; f="$(SETTINGS)"
  if [ -f "$f" ] && jq -e 'type=="object"' "$f" >/dev/null 2>&1; then
    jq -s '
      .[0] as $d | .[1] as $u
      | $d
      | .schema_version = ($u.schema_version // $d.schema_version)
      | ._doc = ($u._doc // $d._doc)
      | .orchestrator = ($d.orchestrator * ($u.orchestrator // {}))
      | .workers = ($d.workers * ($u.workers // {}))
      | .routing = ($u.routing // $d.routing)
    ' <(settings_defaults_json) "$f"
  else
    settings_defaults_json
  fi
}

settings_validate_agent() {
  case "$2" in claude|codex|cursor|opencode|pi|prime) return 0 ;; esac
  echo "config set: $1 must be one of: claude, codex, cursor, opencode, pi" >&2; exit 2
}
settings_validate_runner() {
  case "$2" in pane|headless) return 0 ;; esac
  echo "config set: $1 must be one of: pane, headless" >&2; exit 2
}
settings_validate_nonneg() {
  jq -en --argjson n "$2" '$n | (type=="number") and (. >= 0)' >/dev/null 2>&1 \
    || { echo "config set: $1 must be numeric and >= 0" >&2; exit 2; }
}
settings_validate_min1() {
  jq -en --argjson n "$2" '$n | (type=="number") and (. >= 1)' >/dev/null 2>&1 \
    || { echo "config set: $1 must be numeric and >= 1" >&2; exit 2; }
}
# routing rules: {pattern, agent} required; runner (pane|headless) and model (string) optional
settings_validate_routing() {
  jq -e '
    type=="array" and all(.[]; type=="object"
      and ((.pattern // "") | type=="string" and length > 0)
      and (.agent | IN("claude","codex","cursor","opencode","pi"))
      and ((.runner // "pane") | IN("pane","headless"))
      and ((.model // "") | type=="string"))
  ' >/dev/null 2>&1 || { echo "config set: routing must be a JSON array of {pattern, agent[, runner, model]} rules" >&2; exit 2; }
}

settings_jq_path() {
  case "$1" in
    schema_version) echo '.schema_version' ;;
    _doc) echo '._doc' ;;
    orchestrator.agent) echo '.orchestrator.agent' ;;
    orchestrator.runner) echo '.orchestrator.runner' ;;
    workers.agent) echo '.workers.agent' ;;
    workers.runner) echo '.workers.runner' ;;
    workers.max) echo '.workers.max' ;;
    workers.base) echo '.workers.base' ;;
    workers.model) echo '.workers.model' ;;
    workers.settle_seconds) echo '.workers.settle_seconds' ;;
    workers.wait_timeout_minutes) echo '.workers.wait_timeout_minutes' ;;
    routing) echo '.routing' ;;
    *) echo "unknown config path: $1" >&2; exit 2 ;;
  esac
}

live_tail() { awk -v m="$MARKER" 'p{print} index($0,m){p=1}' "$1"; }   # content below the marker
keep_head() { awk -v m="$MARKER" '{print} index($0,m){exit}' "$1"; }   # boilerplate through the marker
# reset a marker file to boilerplate-through-marker (post-refile NOTES truncation);
# run under with_lock "<file>.lock" per the locking convention above
notes_truncate() {
  local nf="$1" tmp
  tmp="$(mktemp "$(dirname "$nf")/.notes.XXXXXX")"
  if keep_head "$nf" > "$tmp"; then mv "$tmp" "$nf"; else rm -f "$tmp"; return 1; fi
}
has_ink()   { printf '%s' "$1" | grep -q '[^[:space:]]'; }

# context.md body: everything after the closing --- of the annotation header
body_of() {
  [ -f "$1" ] || return 0
  if head -1 "$1" | grep -qx -- '---'; then awk 'c>=2{print} /^---$/{c++}' "$1"; else cat "$1"; fi
}
# value of a key from the annotation header (comments stripped)
hdr_get() {
  awk -v k="$2" '
    NR==1 && $0!="---"{exit}
    NR>1 && $0=="---"{exit}
    $0 ~ "^"k":"{sub("^"k":[[:space:]]*",""); sub("[[:space:]]*#.*$",""); print; exit}
  ' "$1" 2>/dev/null || true
}
# write_header <area> <related-csv> <status-or-empty>
write_header() {
  printf -- '---\narea: %s\n' "$1"
  printf 'related: [%s]   # where to find the sibling pieces\n' "$2"
  printf 'deep: ./deep/                   # lossless material for this area\n'
  printf 'updated: %s\n' "$(ts)"
  [ -z "$3" ] || printf 'status: %s\n' "$3"
  printf -- '---\n'
}
# first non-empty, non-heading line, "- [ts] " prefix stripped — used as a summary
first_line() { awk 'NF && $1 !~ /^#/ {print; exit}' | sed -E 's/^- \[[^]]+\] //' | cut -c1-160; }

# value of a key from a proposal's YAML frontmatter (between the two --- fences)
frontmatter_get() {
  awk -v k="$2" 'BEGIN{c=0} { if ($0=="---"){c++; if (c==2) exit; next}
    if (c==1 && $0 ~ "^"k":"){sub("^"k":[[:space:]]*","");print;exit} }' "$1" 2>/dev/null
}
# rewrite the `status:` line inside a proposal's frontmatter fence, body untouched
set_status() { with_lock "$1.lock" set_status_locked "$1" "$2"; }
set_status_locked() {
  local f="$1" st="$2" tmp
  tmp="$(mktemp "$(dirname "$f")/.status.XXXXXX")"
  if awk -v st="$st" 'BEGIN{c=0}
    { if ($0=="---"){c++; print; next}
      if (c==1 && $0 ~ /^status:/){print "status: " st} else {print} }' "$f" > "$tmp"
  then mv "$tmp" "$f"; else rm -f "$tmp"; return 1; fi
}
# rewrite one `<key>:` line inside a proposal's frontmatter fence, body untouched;
# the key must already exist in the fence (a missing key is a silent no-op — legacy proposals)
set_frontmatter() { with_lock "$1.lock" set_frontmatter_locked "$1" "$2" "$3"; }
set_frontmatter_locked() {
  local f="$1" key="$2" val="$3" tmp
  tmp="$(mktemp "$(dirname "$f")/.fm.XXXXXX")"
  if awk -v k="$key" -v v="$val" 'BEGIN{c=0}
    { if ($0=="---"){c++; print; next}
      if (c==1 && index($0, k ":")==1){print k ": " v} else {print} }' "$f" > "$tmp"
  then mv "$tmp" "$f"; else rm -f "$tmp"; return 1; fi
}

# ---------- init: scaffold .m2herd/ from templates/m2herd/ --------------------
init() {
  resolve_dir
  local tmpl m2="$DIR/.m2herd"
  tmpl="$(tmpl_dir)" || { echo "templates/m2herd/ not found next to $0" >&2; exit 1; }
  mkdir -p "$m2/context" "$m2/dispatch" "$m2/inbox"
  [ -f "$m2/RESUME.md" ] || cp "$tmpl/RESUME.md" "$m2/RESUME.md"
  [ -f "$m2/NOTES.md" ]  || cp "$tmpl/NOTES.md"  "$m2/NOTES.md"
  [ -f "$m2/inbox/STEER.md" ] || cp "$tmpl/inbox/STEER.md" "$m2/inbox/STEER.md"
  mkdir -p "$m2/evolver" "$m2/runs"
  [ -f "$m2/evolver/README.md" ]  || cp "$tmpl/evolver/README.md"  "$m2/evolver/README.md"  2>/dev/null || true
  [ -f "$m2/evolver/LESSONS.md" ] || cp "$tmpl/evolver/LESSONS.md" "$m2/evolver/LESSONS.md" 2>/dev/null || true
  [ -f "$m2/runs/README.md" ]     || cp "$tmpl/runs/README.md"     "$m2/runs/README.md"     2>/dev/null || true
  [ -f "$m2/settings.json" ]       || cp "$tmpl/settings.json"      "$m2/settings.json"      2>/dev/null || settings_defaults_json > "$m2/settings.json"
  # declared topology (v2.3). Seeded ONCE — an existing graph.json is never
  # overwritten, and no other command in this script may write it (contract §4:
  # topology edits ship as evolver proposals applied by a human).
  [ -f "$m2/graph.json" ]          || cp "$tmpl/graph.json"         "$m2/graph.json"         2>/dev/null || graph_seed_json > "$m2/graph.json"
  if [ ! -f "$m2/overview.json" ]; then
    local tmp; tmp="$(mktemp "$m2/.overview.XXXXXX")"
    if jq --arg g "$GOAL" --arg ts "$(ts)" '.goal=$g | .updated_at=$ts' "$tmpl/overview.json" > "$tmp"
    then mv "$tmp" "$m2/overview.json"; else rm -f "$tmp"; return 1; fi
  else
    # backfill optional v1.2 fields on older fabrics; empty done_when = "intent not yet coached"
    ov_put --arg g "$GOAL" --arg ts "$(ts)" '
      (if $g != "" then .goal=$g | .updated_at=$ts else . end)
      | .done_when = (.done_when // "") | .open_questions = (.open_questions // [])'
  fi
  if ! grep -qxF '.m2herd/' "$DIR/.gitignore" 2>/dev/null; then
    # a .gitignore without a trailing newline would glue '.m2herd/' onto its last pattern
    if [ -s "$DIR/.gitignore" ] && [ -n "$(tail -c1 "$DIR/.gitignore" 2>/dev/null)" ]; then echo >> "$DIR/.gitignore"; fi
    printf '.m2herd/\n' >> "$DIR/.gitignore"
  fi
  log "initialized .m2herd/ at $m2 (gitignored)"
}

# ---------- note: append a timestamped line below the marker ------------------
note() {
  resolve_dir; need_init
  [ -n "$TEXT" ] || { echo "note needs text: m2herd.sh note \"…\"" >&2; exit 2; }
  printf -- '- [%s] %s\n' "$(ts)" "$TEXT" >> "$DIR/.m2herd/NOTES.md"
  log "noted → .m2herd/NOTES.md"
}

# ---------- refile: move live notes into context/<area>/ ----------------------
refile() {
  resolve_dir; need_init
  [ -n "$AREA" ] || { echo "refile needs --area A" >&2; exit 2; }
  validate_token area "$AREA"
  local m2="$DIR/.m2herd" adir="$DIR/.m2herd/context/$AREA" cf now body related live first tmp
  cf="$adir/context.md"; now="$(ts)"
  mkdir -p "$adir/deep"
  body="$(body_of "$cf")"
  related="$(hdr_get "$cf" related | tr -d '[]')"
  [ -n "$related" ] || related="$(jq -r --arg n "$AREA" '[.areas[]?|select(.name==$n)|(.related//[])|join(", ")][0] // ""' "$(OV)")"
  live="$(live_tail "$m2/NOTES.md")"
  tmp="$(mktemp "$adir/.context.XXXXXX")"
  {
    write_header "$AREA" "$related" ""      # refiling (re)activates the area
    [ -z "$body" ] || printf '%s\n' "$body"
    if has_ink "$live"; then printf '\n## refiled %s\n\n%s\n' "$now" "$live"; fi
  } > "$tmp" && mv "$tmp" "$cf" || { rm -f "$tmp"; return 1; }
  if has_ink "$live"; then
    with_lock "$m2/NOTES.md.lock" notes_truncate "$m2/NOTES.md"
    log "refiled live notes → context/$AREA/context.md"
  else
    log "no live notes to move — context/$AREA/ refreshed"
  fi
  first="$(printf '%s\n' "$live" | first_line)"
  ov_put --arg n "$AREA" --arg ts "$now" --arg s "$first" '
    .updated_at=$ts
    | if any(.areas[]?; .name==$n) then
        .areas = [ .areas[] | if .name==$n
                   then (.status="active" | (if $s!="" then .summary=$s else . end))
                   else . end ]
      else
        .areas += [{name:$n, path:(".m2herd/context/"+$n+"/"), summary:$s, related:[], status:"active"}]
      end'
  log "overview.json updated (area $AREA)"
}

# ---------- sync: regenerate overview from the context/ tree ------------------
# emit areas[] as JSON from the context/ tree (file header wins; overview summary is fallback)
areas_from_tree() {
  local m2="$DIR/.m2herd" areas="[]" d name cf summary related status
  for d in "$m2"/context/*/; do
    [ -d "$d" ] || continue
    name="$(basename "$d")"; cf="${d}context.md"
    related="$(hdr_get "$cf" related | tr -d '[]')"
    status="$(hdr_get "$cf" status)"; [ "$status" = "archived" ] || status="active"
    summary="$(body_of "$cf" | first_line)"
    [ -n "$summary" ] || summary="$(jq -r --arg n "$name" '[.areas[]?|select(.name==$n)|.summary][0] // ""' "$(OV)")"
    areas="$(jq --arg n "$name" --arg s "$summary" --arg st "$status" --arg rel "$related" \
      '. + [{name:$n, path:(".m2herd/context/"+$n+"/"), summary:$s,
             related: ($rel | split(",") | map(gsub("^\\s+|\\s+$";"")) | map(select(.!=""))),
             status:$st}]' <<<"$areas")"
  done
  printf '%s' "$areas"
}

# refresh RESUME.md: regenerate boilerplate + snapshot above the marker, preserve below
refresh_resume() { with_lock "$DIR/.m2herd/RESUME.md.lock" refresh_resume_locked; }
refresh_resume_locked() {
  local m2="$DIR/.m2herd" resume tpl live tmp
  resume="$m2/RESUME.md"; tpl="$(tmpl_dir)/RESUME.md"
  [ -f "$tpl" ] || { echo "template RESUME.md not found next to $0" >&2; exit 1; }
  live=""
  [ -f "$resume" ] && live="$(live_tail "$resume")"
  has_ink "$live" || live="$(live_tail "$tpl")"
  tmp="$(mktemp "$m2/.resume.XXXXXX")"
  {
    awk '{print} /^-->$/{exit}' "$tpl"
    echo
    echo "# RESUME"
    echo
    jq -r '
      "goal:   " + (if (.goal//"")=="" then "(none)" else .goal end),
      "status: " + (.status//"active"),
      "areas:  " + ((.areas//[])|map(select((.status//"active")!="archived"))|length|tostring)
                 + " active, " + ((.areas//[])|map(select((.status//"active")=="archived"))|length|tostring) + " archived",
      "synced: " + (.updated_at//"?")' "$(OV)"
    echo
    printf '%s\n' "$MARKER"
    printf '%s\n' "$live"
  } > "$tmp" && mv "$tmp" "$resume" || { rm -f "$tmp"; return 1; }
}

# DRIFT lines for overview.json vs the context/ tree; returns 1 when drift exists
drift_report() {
  local m2="$DIR/.m2herd" tree ov missing orphan drift=0 n
  tree="$(for d in "$m2"/context/*/; do [ -d "$d" ] || continue; basename "$d"; done | sort; true)"
  ov="$(jq -r '.areas[]?.name' "$(OV)" | sort)"
  missing="$(comm -23 <(printf '%s\n' "$tree" | sed '/^$/d') <(printf '%s\n' "$ov" | sed '/^$/d'))"
  orphan="$(comm -13 <(printf '%s\n' "$tree" | sed '/^$/d') <(printf '%s\n' "$ov" | sed '/^$/d'))"
  # here-string while-read (not `for n in $var`): area names with spaces stay whole
  if [ -n "$missing" ]; then drift=1; while IFS= read -r n; do [ -n "$n" ] || continue; echo "DRIFT missing: context/$n/ exists but overview.json has no area '$n'"; done <<<"$missing"; fi
  if [ -n "$orphan" ];  then drift=1; while IFS= read -r n; do [ -n "$n" ] || continue; echo "DRIFT orphan:  overview.json lists area '$n' but context/$n/ does not exist"; done <<<"$orphan"; fi
  [ "$drift" -eq 0 ]
}

sync_cmd() {
  resolve_dir; need_init
  local now; now="$(ts)"
  if [ "$CHECK" -eq 1 ]; then
    # drift report only — the living-harness loop treats drift as an ERROR (exit 3)
    if drift_report; then echo "in sync (overview.json matches context/ tree)"; return 0; fi
    echo "drift detected — repair with: m2herd.sh sync --dir $DIR"
    exit 3
  fi
  local areas
  areas="$(areas_from_tree)"
  ov_put --argjson a "$areas" --arg ts "$now" '.areas=$a | .updated_at=$ts'
  log "overview.json areas synced ($(jq 'length' <<<"$areas") from context/)"
  refresh_resume
  log "RESUME.md skeleton refreshed (live notes preserved)"
}

# ---------- archive: distill a done area (decay discipline) -------------------
archive() {
  resolve_dir; need_init
  [ -n "$AREA" ] || { echo "archive needs --area A" >&2; exit 2; }
  validate_token area "$AREA"
  local m2="$DIR/.m2herd" cf="$DIR/.m2herd/context/$AREA/context.md" now related summary tmp
  [ -f "$cf" ] || { echo "no such area to archive: context/$AREA/context.md" >&2; exit 1; }
  now="$(ts)"
  related="$(hdr_get "$cf" related | tr -d '[]')"
  summary="$(body_of "$cf" | awk 'NF' | head -10)"
  tmp="$(mktemp "$(dirname "$cf")/.context.XXXXXX")"
  {
    write_header "$AREA" "$related" "archived"
    [ -z "$summary" ] || printf '%s\n' "$summary"
  } > "$tmp" && mv "$tmp" "$cf" || { rm -f "$tmp"; return 1; }
  ov_put --arg n "$AREA" --arg ts "$now" '
    .updated_at=$ts
    | if any(.areas[]?; .name==$n) then
        .areas = [ .areas[] | if .name==$n then .status="archived" else . end ]
      else
        .areas += [{name:$n, path:(".m2herd/context/"+$n+"/"), summary:"", related:[], status:"archived"}]
      end'
  log "archived context/$AREA/ (distilled to <=10 summary lines; deep/ untouched)"
}

# ---------- status -----------------------------------------------------------
status_cmd() {
  resolve_dir; need_init
  echo "workspace: $DIR/.m2herd"
  jq -r '
    def act:  (.areas//[]) | map(select((.status//"active")!="archived"));
    def arch: (.areas//[]) | map(select((.status//"active")=="archived"));
    "goal:    " + (if (.goal//"")=="" then "(none)" else .goal end),
    "done:    " + (if (.done_when//"")=="" then "(intent not yet coached — set done_when)" else .done_when end),
    "status:  " + (.status//"active"),
    "updated: " + (.updated_at//"?"),
    "notes:   " + (.notes_file//".m2herd/NOTES.md"),
    "resume:  " + (.resume_file//".m2herd/RESUME.md"),
    ("areas (" + (act|length|tostring) + " active):"),
    (act[] | "  - " + .name + "  " + .path
       + (if (.summary//"")!="" then "  — " + .summary else "" end)
       + (if ((.related//[])|length)>0 then "  (related: " + (.related|join(", ")) + ")" else "" end)),
    ("workers (" + ((.workers//[])|length|tostring) + "):"),
    ((.workers//[])[] | "  - " + .slice + "  [" + (.state//"?") + "]  pane=" + (.pane_id//"-") + "  branch=" + (.branch//"-")),
    (if (arch|length)>0 then "archived: " + (arch|map(.name)|join(", ")) else empty end)
  ' "$(OV)"
}

# ---------- config: .m2herd/settings.json -----------------------------------
config_list() {
  local eff
  eff="$(settings_effective_json)"
  jq -r --argjson d "$(settings_defaults_json)" '
    def mark($p; $v): if $v != ($d | getpath($p)) then "* " else "  " end;
    (mark(["schema_version"]; .schema_version) + "schema_version=" + (.schema_version|tostring)),
    (mark(["orchestrator","agent"]; .orchestrator.agent) + "orchestrator.agent=" + .orchestrator.agent),
    (mark(["orchestrator","runner"]; .orchestrator.runner) + "orchestrator.runner=" + .orchestrator.runner),
    (mark(["workers","agent"]; .workers.agent) + "workers.agent=" + .workers.agent),
    (mark(["workers","runner"]; .workers.runner) + "workers.runner=" + .workers.runner),
    (mark(["workers","max"]; .workers.max) + "workers.max=" + (.workers.max|tostring)),
    (mark(["workers","base"]; .workers.base) + "workers.base=" + .workers.base),
    (mark(["workers","model"]; .workers.model) + "workers.model=" + .workers.model),
    (mark(["workers","settle_seconds"]; .workers.settle_seconds) + "workers.settle_seconds=" + (.workers.settle_seconds|tostring)),
    (mark(["workers","wait_timeout_minutes"]; .workers.wait_timeout_minutes) + "workers.wait_timeout_minutes=" + (.workers.wait_timeout_minutes|tostring)),
    (mark(["routing"]; .routing) + "routing=" + (.routing|tojson))
  ' <<<"$eff"
}

config_get() {
  [ -n "$CONFIG_PATH" ] || { echo "usage: m2herd.sh config get <dotted.path> [--dir P]" >&2; exit 2; }
  local filter; filter="$(settings_jq_path "$CONFIG_PATH")"
  settings_effective_json | jq -cr "$filter"
}

settings_set_locked() {
  local key="$1" value="$2" f tmp eff
  f="$(SETTINGS)"
  mkdir -p "$(dirname "$f")"
  case "$key" in
    orchestrator.agent|workers.agent) settings_validate_agent "$key" "$value" ;;
    orchestrator.runner|workers.runner) settings_validate_runner "$key" "$value" ;;
    workers.max) settings_validate_nonneg "$key" "$value" ;;
    workers.base|workers.model) : ;;   # free-form strings (branch name / model id)
    workers.settle_seconds) settings_validate_nonneg "$key" "$value" ;;
    workers.wait_timeout_minutes) settings_validate_min1 "$key" "$value" ;;
    routing) printf '%s' "$value" | settings_validate_routing ;;
    *) echo "unknown or read-only config path: $key" >&2; exit 2 ;;
  esac
  eff="$(settings_effective_json)"
  tmp="$(mktemp "$(dirname "$f")/.settings.json.XXXXXX")"
  case "$key" in
    orchestrator.agent)  jq --arg v "$value" '.orchestrator.agent=$v' <<<"$eff" > "$tmp" ;;
    orchestrator.runner) jq --arg v "$value" '.orchestrator.runner=$v' <<<"$eff" > "$tmp" ;;
    workers.agent)       jq --arg v "$value" '.workers.agent=$v' <<<"$eff" > "$tmp" ;;
    workers.runner)      jq --arg v "$value" '.workers.runner=$v' <<<"$eff" > "$tmp" ;;
    workers.max)         jq --argjson v "$value" '.workers.max=$v' <<<"$eff" > "$tmp" ;;
    workers.base)        jq --arg v "$value" '.workers.base=$v' <<<"$eff" > "$tmp" ;;
    workers.model)       jq --arg v "$value" '.workers.model=$v' <<<"$eff" > "$tmp" ;;
    workers.settle_seconds)       jq --argjson v "$value" '.workers.settle_seconds=$v' <<<"$eff" > "$tmp" ;;
    workers.wait_timeout_minutes) jq --argjson v "$value" '.workers.wait_timeout_minutes=$v' <<<"$eff" > "$tmp" ;;
    routing)             jq --argjson v "$value" '.routing=$v' <<<"$eff" > "$tmp" ;;
  esac
  if jq '.' "$tmp" > "$tmp.pretty"; then mv "$tmp.pretty" "$tmp"; else rm -f "$tmp" "$tmp.pretty"; return 1; fi
  mv "$tmp" "$f"
}

config_set() {
  [ -n "$CONFIG_PATH" ] && [ -n "$CONFIG_VALUE" ] \
    || { echo "usage: m2herd.sh config set <dotted.path> <value> [--dir P]" >&2; exit 2; }
  with_lock "$(SETTINGS).lock" settings_set_locked "$CONFIG_PATH" "$CONFIG_VALUE"
}

config_cmd() {
  resolve_dir; need_init
  case "${CONFIG_ACTION:-}" in
    list) config_list ;;
    get)  config_get ;;
    set)  config_set ;;
    *) echo "usage: m2herd.sh config {list|get|set} ... [--dir P]" >&2; exit 2 ;;
  esac
}

# ---------- resume -----------------------------------------------------------
resume_cmd() {
  resolve_dir; need_init
  # ~40-line report cap: RESUME.md (leading comment stripped, head ≤20 lines),
  # areas (≤8 + one rollup line), lessons stay last-5. Full detail on disk.
  local rf="$DIR/.m2herd/RESUME.md" body blines
  if grep -q '^-->$' "$rf" 2>/dev/null; then body="$(awk 'p{print} /^-->$/{p=1}' "$rf")"; else body="$(cat "$rf")"; fi
  blines="$(printf '%s\n' "$body" | wc -l | tr -d ' ')"
  if [ "$blines" -gt 20 ]; then
    printf '%s\n' "$body" | head -20
    echo "… ($((blines - 20)) more lines — read .m2herd/RESUME.md)"
  else
    printf '%s\n' "$body"
  fi
  echo
  echo "areas:"
  jq -r '
    def act: [ (.areas//[])[] | select((.status//"active")!="archived") ];
    (act[:8][] | "  - " + .name + ": " + (if (.summary//"")=="" then "(no summary)" else .summary end) + "  → " + .path),
    (if (act|length) > 8
     then "  …and " + ((act|length) - 8 | tostring) + " more areas — m2herd status for all"
     else empty end),
    (if ((.areas//[])|map(select((.status//"active")=="archived"))|length)>0
     then "  archived: " + ((.areas//[])|map(select((.status//"active")=="archived")|.name)|join(", "))
     else empty end)
  ' "$(OV)"
  local lf="$DIR/.m2herd/evolver/LESSONS.md" tail5
  if [ -f "$lf" ]; then
    tail5="$(live_tail "$lf" | awk 'NF' | tail -5)"
    if has_ink "$tail5"; then
      echo
      echo "Recent factory lessons:"
      printf '%s\n' "$tail5" | sed 's/^/  /'
    fi
  fi
}

# ---------- gist: the .m2herd → AMS memory bridge ------------------------------
gist_cmd() {
  resolve_dir; need_init
  local g
  g="$(jq -r '
    def act: (.areas//[]) | map(select((.status//"active")!="archived"));
    "m2herd gist — goal: " + (if (.goal//"")=="" then "(none)" else .goal end)
    + " [" + (.status//"active") + ", updated " + (.updated_at//"?") + ", "
    + (act|length|tostring) + " active area(s)]."
    + (if (act|length)>0
       then "\n" + (act | map("- " + .name + ": " + (if (.summary//"")=="" then "(no summary)" else .summary end)) | join("\n"))
       else "" end)
  ' "$(OV)")"
  if [ "$PUSH" -eq 1 ]; then
    if [ -n "${M2HERD_GIST_CMD:-}" ]; then
      printf '%s\n' "$g" | sh -c "$M2HERD_GIST_CMD"
      log "gist pushed via \$M2HERD_GIST_CMD"
    else
      printf '%s\n' "$g"
      log "note: \$M2HERD_GIST_CMD not set — printed the gist instead of pushing"
    fi
  else
    printf '%s\n' "$g"
  fi
}

# ---------- next: the self-prompting primitive --------------------------------
# first spawned|working worker whose pane is gone or idle (needs herdr to verify; else none).
# Headless workers (mode=headless, or pane_id "-"/empty) have no pane in `agent list`
# — never mark them gone from it; judge liveness by their recorded pid (kill -0)
# when present, else skip: a live headless worker must NOT trigger a collect nudge.
stale_worker() {
  command -v herdr >/dev/null 2>&1 || return 0
  local agents; agents="$(herdr agent list 2>/dev/null)" || return 0
  [ -n "$agents" ] || return 0
  jq -r '(.workers // [])[] | select(.state=="spawned" or .state=="working")
         | [.slice, (.pane_id // ""), (.mode // "tui"), ((.pid // "")|tostring)] | join("\u001f")' "$(OV)" \
  | while IFS=$'\x1f' read -r slice pane mode pid; do
      [ -n "$slice" ] || continue
      if [ "$mode" = "headless" ] || [ "$pane" = "-" ] || [ -z "$pane" ]; then
        if [ -n "$pid" ] && [ "$pid" != "null" ] && [ "$pid" -gt 0 ] 2>/dev/null; then
          kill -0 "$pid" 2>/dev/null || { echo "$slice"; break; }
        fi
        continue
      fi
      st="$(jq -r --arg p "$pane" '[.result.agents[]? | select(.pane_id==$p) | .agent_status][0] // "gone"' <<<"$agents")"
      if [ "$st" = "gone" ] || [ "$st" = "idle" ]; then echo "$slice"; break; fi
    done
}

# Is a machineroom tab (label machineroom, or pre-rename m2herd-notes) watching
# THIS repo? "Watching" = one of the tab's panes is cwd'd inside $DIR. Degrades
# to "yes" (suppressing the nudge) when herdr is absent/unreachable, and can be
# forced off with M2HERD_SKIP_ROOM_CHECK=1 (selftest runs in rooms-less tmpdirs).
machineroom_watching() {
  [ "${M2HERD_SKIP_ROOM_CHECK:-}" = "1" ] && return 0
  command -v herdr >/dev/null 2>&1 || return 0
  local tabs panes
  tabs="$(herdr tab list 2>/dev/null | jq -r '[.result.tabs[]? | select((.label//"")=="machineroom" or (.label//"")=="m2herd-notes") | .tab_id] | join(" ")' 2>/dev/null || true)"
  [ -n "$tabs" ] || { herdr status >/dev/null 2>&1 || return 0; return 1; }   # server down → suppress; up + no tabs → nudge
  local t
  for t in $tabs; do
    if herdr pane list 2>/dev/null | jq -e --arg t "$t" --arg d "$DIR" \
        '[.result.panes[]? | select(.tab_id==$t and ((.cwd//"") | startswith($d)))] | length > 0' >/dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

# active area with the biggest context.md (offload target for the budget rung)
largest_area() {
  local n sz best="" bestsz=0
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    sz="$(wc -c < "$DIR/.m2herd/context/$n/context.md" 2>/dev/null | tr -d ' ')" || sz=0
    case "$sz" in ''|*[!0-9]*) sz=0 ;; esac
    if [ "$sz" -gt "$bestsz" ]; then bestsz="$sz"; best="$n"; fi
  done < <(jq -r '(.areas//[])[] | select((.status//"active")!="archived") | .name' "$(OV)")
  printf '%s' "$best"
}

# mechanical priority walk — NO LLM, exactly one "NEXT: " line.
# Ladder order (first hit wins): drift → context budget (fresh bridge ≥75%) →
# steer inbox → machineroom up → coach intent (done_when) → refile notes →
# collect stale worker → failed worker → reap finished panes → open question →
# compare/dispatch.
next_cmd() {
  resolve_dir; need_init
  local m2="$DIR/.m2herd" w q bf pct mt big
  if ! drift_report >/dev/null; then
    echo "NEXT: context drift — run: m2herd sync"; return 0
  fi
  # budget rung: fresh (≤30 min) bridge file at ≥75% → offload before anything piles on
  bf="$(newest_bridge_file)"
  if [ -n "$bf" ]; then
    mt="$(file_mtime "$bf")"
    if [ $(( $(date -u +%s) - mt )) -le 1800 ]; then
      pct="$(bridge_pct "$bf")"
      if [ "$pct" -ge 75 ]; then
        big="$(largest_area)"; [ -n "$big" ] || big="<pick>"
        echo "NEXT: context at ${pct}% — offload: m2herd refile --area $big, or archive stale areas"; return 0
      fi
    fi
  fi
  if [ -f "$m2/inbox/STEER.md" ] && has_ink "$(live_tail "$m2/inbox/STEER.md")"; then
    if command -v m2herd-steer >/dev/null 2>&1; then
      echo "NEXT: triage steering — m2herd-steer list --open, one ledger action per item (templates/herd/rules/STEER.md)"
    else
      echo "NEXT: drain steering — read .m2herd/inbox/STEER.md, act, then clear below the marker"
    fi; return 0
  fi
  if ! machineroom_watching; then
    echo "NEXT: bring up the machineroom — run: m2herd-up up --room-only --repo $DIR"; return 0
  fi
  if [ -z "$(jq -r '.done_when // ""' "$(OV)")" ]; then
    echo "NEXT: coach the intent — set done_when + record open_questions (m2herd.sh has no opinion; you do)"; return 0
  fi
  if has_ink "$(live_tail "$m2/NOTES.md")"; then
    echo "NEXT: refile notes — run: m2herd refile --area <pick>"; return 0
  fi
  w="$(stale_worker)"
  if [ -n "$w" ]; then
    echo "NEXT: collect worker $w — run: m2herd-up collect --slice $w"; return 0
  fi
  w="$(jq -r '[(.workers // [])[] | select((.state//"")=="failed") | .slice][0] // ""' "$(OV)")"
  if [ -n "$w" ]; then
    echo "NEXT: worker $w failed — read dispatch/$w.out.md, then retry or clean up"; return 0
  fi
  w="$(reapable_count)"
  if [ "${w:-0}" -gt 0 ] 2>/dev/null; then
    echo "NEXT: reap $w finished worker pane(s) — run: m2herd reap (idle agents hold API connections)"; return 0
  fi
  q="$(jq -r '(.open_questions // [])[0] // ""' "$(OV)")"
  if [ -n "$q" ]; then
    echo "NEXT: resolve open question: $q"; return 0
  fi
  echo "NEXT: compare RESUME.md against goal/done_when and dispatch or finish"
}

# ---------- boot: single-command entry point ----------------------------------
# init (if needed) + sync + resume + next, with a git-repo preflight. Worker
# dispatch relies on git worktrees/branches, so a non-git --dir gets a loud
# (but non-fatal) heads-up here — same tput-on-tty-else-plain pattern as dashboard.
boot() {
  resolve_dir
  local B="" Y="" R=""
  if { [ -t 1 ] || [ "${M2HERD_FORCE_TTY:-}" = "1" ]; } && command -v tput >/dev/null 2>&1; then
    B="$(tput bold 2>/dev/null || true)"; Y="$(tput setaf 3 2>/dev/null || true)"; R="$(tput sgr0 2>/dev/null || true)"
  fi
  if ! git -C "$DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    printf '%s⚠ WARNING: %s is not a git repository%s\n' "$B$Y" "$DIR" "$R" >&2
    printf '%sm2herd worker dispatch relies on git worktrees/branches — run `git init` first.%s\n' "$B$Y" "$R" >&2
  fi
  if [ -f "$(OV)" ]; then
    log "boot: .m2herd/ already present at $DIR/.m2herd — skipping init"
  else
    init
  fi
  sync_cmd
  resume_cmd
  next_cmd
}

# ---------- dashboard: tier-1 TUI — a pure read-only renderer -----------------
# One writer (the orchestrator), many watchers: this code path NEVER writes state.
# herdr READS (agent list) are allowed; herdr sends/closes are FORBIDDEN here.
epoch_of() { date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$1" +%s 2>/dev/null || date -u -d "$1" +%s 2>/dev/null || echo 0; }
# GNU first, BSD fallback. GNU `stat -f` SUCCEEDS with a filesystem dump and GNU
# `date -r` means file-mtime, so the naive BSD-first || chains break on Linux.
file_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }
fmt_epoch()  { date -d "@$1" "+$2" 2>/dev/null || date -r "$1" "+$2" 2>/dev/null || true; }
age_secs() { # epoch → humanized 42s / 3m / 7h / 4d
  local now d
  [ "${1:-0}" -gt 0 ] || { echo "?"; return 0; }
  now="$(date -u +%s)"; d=$((now - $1)); [ "$d" -ge 0 ] || d=0
  if   [ "$d" -lt 60 ];    then echo "${d}s"
  elif [ "$d" -lt 3600 ];  then echo "$((d/60))m"
  elif [ "$d" -lt 86400 ]; then echo "$((d/3600))h"
  else                          echo "$((d/86400))d"; fi
}
age_of() { age_secs "$(epoch_of "${1:-}")"; }

# newest claude-ctx-*.json bridge file OWNED BY THIS UID under $BRIDGE_DIR
# (default /tmp; M2HERD_BRIDGE_DIR overrides — selftest isolation). Prints the
# path, or nothing. Null-safe glob loop — no `ls -t` word-splitting, and /tmp
# is world-writable so foreign-uid bridge files are ignored.
BRIDGE_DIR="${M2HERD_BRIDGE_DIR:-/tmp}"
newest_bridge_file() {
  local f="" c mt best=0
  for c in "$BRIDGE_DIR"/claude-ctx-*.json; do
    [ -f "$c" ] || continue                              # unmatched glob stays literal
    [ -O "$c" ] || continue                              # not ours → ignore
    jq -e '.used_pct|numbers' "$c" >/dev/null 2>&1 || continue
    mt="$(file_mtime "$c")"
    case "$mt" in ''|*[!0-9]*) mt=0 ;; esac   # never let a stat surprise reach the integer tests
    if [ "$mt" -gt "$best" ]; then best="$mt"; f="$c"; fi
  done
  [ -n "$f" ] && printf '%s' "$f"
  return 0
}
# integer used_pct from a bridge file ("83.4" → 83; garbage → 0)
bridge_pct() {
  local pct; pct="$(jq -r '.used_pct' "$1" 2>/dev/null)"; pct="${pct%.*}"
  case "$pct" in ''|*[!0-9]*) pct=0 ;; esac
  printf '%s' "$pct"
}

# budget row from the newest bridge file; silent no-op when none
budget_row() {
  local f pct budget best filled bar
  f="$(newest_bridge_file)"
  [ -n "$f" ] || return 0
  best="$(file_mtime "$f")"
  pct="$(bridge_pct "$f")"
  budget="$(jq -r '.budget // 384000' "$f")"
  filled=$((pct * 20 / 100)); [ "$filled" -le 20 ] || filled=20; [ "$filled" -ge 0 ] || filled=0
  bar="$(printf '%*s' "$filled" '' | tr ' ' '█')$(printf '%*s' "$((20 - filled))" '' | tr ' ' '░')"
  printf 'budget:    %s %s%% of %s · updated %s ago\n' "$bar" "$pct" "$budget" "$(age_secs "$best")"
}

settings_row() {
  [ -f "$(SETTINGS)" ] || return 0
  settings_effective_json | jq -r '"settings: workers=" + .workers.agent + "/" + .workers.runner
    + " max=" + (.workers.max|tostring)
    + " rules=" + ((.routing//[])|length|tostring)'
}

# plain (uncolored) blocks so the side-by-side column merge pads correctly
render_areas() {
  local names n astatus rel aage
  echo "AREAS"
  names="$(jq -r '(.areas//[])[].name' "$(OV)")"
  [ -n "$names" ] || { echo "  (no areas yet)"; return 0; }
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    astatus="$(jq -r --arg n "$n" '[.areas[]|select(.name==$n)|(.status//"active")][0]' "$(OV)")"
    rel="$(jq -r --arg n "$n" '[.areas[]|select(.name==$n)|(.related//[])|join(", ")][0] // ""' "$(OV)")"
    aage="$(age_of "$(hdr_get "$DIR/.m2herd/context/$n/context.md" updated)")"
    if [ "$astatus" = "archived" ]; then
      printf '  %-14s archived  %s\n' "$n" "$aage"
    else
      printf '  %-14s active    %-5s %s\n' "$n" "$aage" "${rel:+(related: $rel)}"
    fi
  done <<<"$names"
}
# desired vs observed: ONE room query; mismatch marked "!"; degrades to "-".
# Dieselbe Quelle wie reap — sonst zeigt die Tafel "gone" fuer ein Pane, das im
# Raum noch steht, und die beiden Kommandos widersprechen sich.
render_workers() {
  local room="" slice desired pane branch mode model tokens obs mark runner
  command -v herdr >/dev/null 2>&1 && room="$(room_panes)"
  echo "WORKERS"
  printf '  %-10s %-9s %-10s %-14s %s\n' "slice" "desired" "observed" "runner" "branch"
  jq -r '(.workers//[])[] | [.slice, (.state//"?"), (.pane_id//""), (.branch//"-"),
         (.mode//"tui"), (.model//""), ((.tokens//"")|tostring)] | join("\u001f")' "$(OV)" \
  | while IFS=$'\x1f' read -r slice desired pane branch mode model tokens; do
      obs="-"; mark=""; runner="tui"
      if [ "$mode" = "headless" ]; then
        obs="headless"; runner="${model:-?}"
        # humanize the spend column (12345 -> 12k)
        if [ -n "$tokens" ]; then
          if [ "$tokens" -ge 1000 ] 2>/dev/null; then runner="$runner $((tokens / 1000))k"; else runner="$runner ${tokens}t"; fi
        fi
      elif [ -n "$room" ]; then
        obs="$(pane_obs "$room" "$pane")"
        case "$desired:$obs" in
          spawned:idle|spawned:gone|working:idle|working:gone|done:working|failed:working) mark=" !" ;;
        esac
      fi
      printf '  %-10s %-9s %-10s %-14s %s\n' "$slice" "$desired" "$obs$mark" "$runner" "$branch"
    done
}

# ---------- self-update: keep the installed engine current --------------------
UPDATE_CACHE="$HOME/.cache/m2herd/update-status"

# engine repo root (through the symlink chain — $0 may be ~/.local/bin/m2herd)
engine_repo() { cd "$(dirname "$(self_path)")/.." 2>/dev/null && pwd; }

# Channel (M2HERD_UPDATE_CHANNEL): `release` (default) follows the newest release tag vX.Y.Z[-pre],
# prereleases included; `stable` skips prereleases; `main` is the pre-3.0 behaviour (ff-only pull of
# main). Every channel only moves forward: an engine at or ahead of the target stays, one with
# commits the target lacks (local work, a feature branch) is left alone and reported as diverged.
# A detached engine (the installer's clone after its first update) moves to the tag; a checkout of
# `main` is fast-forwarded to it and stays on main; any other branch is a working branch — never moved.
UPDATE_CHANNEL="${M2HERD_UPDATE_CHANNEL:-release}"
UPDATE_LOG="$HOME/.cache/m2herd/update.log"
UPDATE_STAMP="$HOME/.cache/m2herd/update-auto.stamp"
# written by an update whose release changed install.sh or hooks/; removed by install.sh, shown by the
# dashboard and the SessionStart digest until then (a status write never touches it)
UPDATE_RELINK="$HOME/.cache/m2herd/relink-needed"

# newest release tag ON ORIGIN by semver (a local or deleted tag never counts) — a prerelease
# sorts below its release ("-" → "~" for sort -V)
latest_release_tag() { # latest_release_tag <channel>  (stdin: `git ls-remote --tags --refs` lines)
  sed 's|.*refs/tags/||' \
    | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$' \
    | { if [ "$1" = stable ]; then grep -v -- '-'; else cat; fi; } \
    | sed 's/-/~/' | sort -V | tail -1 | sed 's/~/-/' || true
}

# fetch and compare: sets UPD_STATE (behind|up-to-date|diverged|branch|none|unknown), UPD_N, UPD_TARGET
update_resolve() { # update_resolve <repo>
  local repo="$1"
  UPD_STATE=unknown; UPD_N=0; UPD_TARGET=""; UPD_BRANCH=""
  case "$UPDATE_CHANNEL" in
    release|stable|main) ;;
    *) echo "self-update: M2HERD_UPDATE_CHANNEL must be release|stable|main (got: $UPDATE_CHANNEL)" >&2; return 2 ;;
  esac
  if [ "$UPDATE_CHANNEL" = main ]; then
    GIT_TERMINAL_PROMPT=0 git -C "$repo" fetch --quiet origin main 2>/dev/null || return 0
    UPD_TARGET=origin/main
  else
    GIT_TERMINAL_PROMPT=0 git -C "$repo" fetch --quiet --tags --force origin 2>/dev/null || return 0
    # the installer clones with --depth 1: without history every tag would look unrelated (diverged)
    if [ "$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null)" = true ]; then
      GIT_TERMINAL_PROMPT=0 git -C "$repo" fetch --quiet --unshallow --tags origin 2>/dev/null || return 0
    fi
    local remote_tags
    remote_tags="$(GIT_TERMINAL_PROMPT=0 git -C "$repo" ls-remote --tags --refs origin 'v*' 2>/dev/null)" || return 0
    UPD_TARGET="$(printf '%s\n' "$remote_tags" | latest_release_tag "$UPDATE_CHANNEL")"
    if [ -z "$UPD_TARGET" ]; then UPD_STATE=none; return 0; fi
    # a tag pushed between the fetch and ls-remote: fetch it by name, or the engine reads as diverged
    git -C "$repo" rev-parse --quiet --verify "refs/tags/$UPD_TARGET" >/dev/null 2>&1 \
      || GIT_TERMINAL_PROMPT=0 git -C "$repo" fetch --quiet --force origin "refs/tags/$UPD_TARGET:refs/tags/$UPD_TARGET" 2>/dev/null \
      || { UPD_STATE=unknown; return 0; }
  fi
  local br; br="$(git -C "$repo" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  if git -C "$repo" merge-base --is-ancestor "$UPD_TARGET" HEAD 2>/dev/null; then
    UPD_STATE=up-to-date
  elif [ -n "$br" ] && [ "$br" != main ]; then
    UPD_STATE=branch; UPD_BRANCH="$br"   # a working branch: someone develops here, the update never moves it
  elif git -C "$repo" merge-base --is-ancestor HEAD "$UPD_TARGET" 2>/dev/null; then
    UPD_STATE=behind; UPD_N="$(git -C "$repo" rev-list --count "HEAD..$UPD_TARGET" 2>/dev/null || echo 0)"
  else
    UPD_STATE=diverged
  fi
}

# the cache the dashboard and m2herd-tui read: "<state> <n> <ts> <target>" (readers use the first three)
update_status_write() { printf '%s %s %s %s\n' "$UPD_STATE" "$UPD_N" "$(ts)" "${UPD_TARGET:--}" > "$UPDATE_CACHE"; }

update_apply() { # update_apply <repo>
  if [ "$UPDATE_CHANNEL" = main ]; then
    GIT_TERMINAL_PROMPT=0 git -C "$1" pull --quiet --ff-only origin main
  elif git -C "$1" symbolic-ref --quiet HEAD >/dev/null 2>&1; then
    git -C "$1" merge --quiet --ff-only "$UPD_TARGET"   # on main (update_resolve): stays a branch
  else
    git -C "$1" -c advice.detachedHead=false checkout --quiet --detach "$UPD_TARGET"
  fi
}

# a release that changes install.sh or hooks/ may add links or hook entries the running install lacks
update_relink_hint() { # update_relink_hint <repo> <old-sha>  — prints the hint and leaves the marker
  git -C "$1" diff --quiet "$2" HEAD -- scripts/install.sh hooks/ 2>/dev/null && return 0
  local what="release $UPD_TARGET"; [ "$UPDATE_CHANNEL" != main ] || what="the update to origin/main"
  local hint="$what changed install.sh or hooks/ — run: $1/scripts/install.sh --local"
  printf '%s\n' "$hint" > "$UPDATE_RELINK" 2>/dev/null || true
  echo "$hint"
}

self_update_cmd() {
  local repo old
  repo="$(engine_repo)" || { echo "self-update: cannot resolve engine repo" >&2; exit 1; }
  git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || { echo "self-update: $repo is not a git repo" >&2; exit 1; }
  mkdir -p "$(dirname "$UPDATE_CACHE")"
  if [ "$AUTO" -eq 1 ]; then self_update_auto "$repo"; return 0; fi
  update_resolve "$repo" || exit 2
  update_status_write
  if [ "$CHECK" -eq 1 ]; then
    case "$UPD_STATE" in
      behind)     echo "update available: $UPD_N commit(s) behind $UPD_TARGET — run: m2herd self-update" ;;
      up-to-date) echo "m2herd up-to-date ($UPDATE_CHANNEL: $UPD_TARGET)" ;;
      diverged)   echo "m2herd engine has commits $UPD_TARGET lacks (local work or a branch) — not updated automatically" ;;
      branch)     echo "m2herd engine is on working branch $UPD_BRANCH — never moved; check out main or $UPD_TARGET to follow releases" ;;
      none)       echo "no release tag on origin yet (channel $UPDATE_CHANNEL)" ;;
      *)          echo "self-update: fetch failed (offline?) — status unknown" ;;
    esac
    return 0
  fi
  if [ -n "$(git -C "$repo" status --porcelain 2>/dev/null)" ]; then
    echo "self-update: REFUSING — engine repo has uncommitted changes: $repo" >&2; exit 2
  fi
  case "$UPD_STATE" in
    up-to-date) log "self-update: up-to-date ($UPDATE_CHANNEL: $UPD_TARGET)"; return 0 ;;
    none)       log "self-update: no release tag on origin yet (channel $UPDATE_CHANNEL)"; return 0 ;;
    unknown)    echo "self-update: fetch failed (offline?)" >&2; exit 1 ;;
    diverged)   echo "self-update: REFUSING — $repo has commits $UPD_TARGET lacks; check out $UPD_TARGET yourself if you mean to drop them" >&2; exit 2 ;;
    branch)     echo "self-update: REFUSING — $repo is on working branch $UPD_BRANCH; check out main (or $UPD_TARGET) to follow releases" >&2; exit 2 ;;
  esac
  old="$(git -C "$repo" rev-parse HEAD)"
  update_apply "$repo"
  UPD_STATE=up-to-date; UPD_N=0; update_status_write
  log "self-update: engine at $UPD_TARGET ($(git -C "$repo" log --oneline -1))"
  update_relink_hint "$repo" "$old"
}

# --auto: what the SessionStart hook and the systemd timer run. Quiet, at most once per
# M2HERD_UPDATE_INTERVAL_HOURS (default 24), one runner at a time, never fails;
# M2HERD_AUTO_UPDATE=0 turns it off. One line per run in ~/.cache/m2herd/update.log.
self_update_auto() { # self_update_auto <repo>
  local repo="$1" h="${M2HERD_UPDATE_INTERVAL_HOURS:-24}" old msg hint
  [ "${M2HERD_AUTO_UPDATE:-1}" != 0 ] || return 0
  case "$h" in ''|*[!0-9]*) h=24 ;; esac
  if [ "$h" -gt 0 ] && [ -f "$UPDATE_STAMP" ] && [ -n "$(find "$UPDATE_STAMP" -mmin "-$((h * 60))" 2>/dev/null)" ]; then
    return 0
  fi
  if command -v flock >/dev/null 2>&1; then
    exec 8>"$UPDATE_STAMP.lock"; flock -n 8 || return 0
  fi
  touch "$UPDATE_STAMP"   # before the fetch, so an offline machine does not retry every session
  if ! update_resolve "$repo"; then msg="bad channel $UPDATE_CHANNEL"
  else
    update_status_write
    if [ "$UPD_STATE" != behind ]; then msg="$UPD_STATE ($UPDATE_CHANNEL: ${UPD_TARGET:--})"
    elif [ -n "$(git -C "$repo" status --porcelain 2>/dev/null)" ]; then msg="skipped: uncommitted changes in $repo ($UPD_TARGET waiting)"
    else
      old="$(git -C "$repo" rev-parse --short HEAD)"
      if update_apply "$repo" >/dev/null 2>&1; then
        UPD_STATE=up-to-date; UPD_N=0; update_status_write
        hint="$(update_relink_hint "$repo" "$old")"
        msg="updated $old -> $UPD_TARGET${hint:+; $hint}"
      else
        msg="update to $UPD_TARGET failed"
      fi
    fi
  fi
  printf '%s %s\n' "$(ts)" "$msg" >> "$UPDATE_LOG" 2>/dev/null || true
}

# header row rendered by dashboard: only when the cached check is fresh (<24h) and behind
update_row() {
  local Y="$1" R="$2" word n when target age now ep
  [ -f "$UPDATE_CACHE" ] || return 0
  read -r word n when target < "$UPDATE_CACHE" 2>/dev/null || return 0
  if [ -s "$UPDATE_RELINK" ]; then   # until install.sh runs again (it removes the marker)
    printf 'update:    %s%s%s\n' "$Y" "$(head -1 "$UPDATE_RELINK")" "$R"; return 0
  fi
  [ "$word" = "behind" ] || return 0
  now="$(date -u +%s)"
  ep="$(epoch_of "$when")"
  # epoch_of returns 0 on parse failure → treat the check as fresh-unknown (age 0)
  if [ "${ep:-0}" -gt 0 ] 2>/dev/null; then
    age=$((now - ep)); [ "$age" -ge 0 ] || age=0
  else
    age=0
  fi
  [ "$age" -lt 86400 ] || return 0
  printf 'update:    %s%s commit(s) behind %s — run: m2herd self-update%s\n' "$Y" "$n" "${target:-}" "$R"
}

# ---------- dashboard --watch: flicker-free repaint loop -----------------------
# Home-cursor redraw (no `clear` per frame → no blink); alt-screen + hidden
# cursor, restored on exit. Refreshes the self-update check every 10 min.
dashboard_watch() {
  local iv="$INTERVAL" chk=600 last=0 now frame stop=0
  case "$iv" in ''|*[!0-9]*) echo "dashboard --interval must be an integer >= 1 (got: $INTERVAL)" >&2; exit 2 ;; esac
  [ "$iv" -ge 1 ] || { echo "dashboard --interval must be an integer >= 1 (got: $INTERVAL)" >&2; exit 2; }
  if command -v tput >/dev/null 2>&1 && [ -t 1 ]; then
    tput smcup 2>/dev/null || true; tput civis 2>/dev/null || true
    # screen restore ONLY on EXIT; INT/TERM just flag the loop to break so the
    # last repaint can't race the restore (no repaint after rmcup)
    trap 'tput cnorm 2>/dev/null || true; tput rmcup 2>/dev/null || true' EXIT
  fi
  trap 'stop=1' INT TERM
  printf '\033[2J'
  while [ "$stop" -eq 0 ]; do
    now="$(date +%s)"
    if [ $((now - last)) -ge "$chk" ]; then
      ( CHECK=1 self_update_cmd >/dev/null 2>&1 ) || true
      last="$now"
    fi
    frame="$(M2HERD_FORCE_TTY=1 COLUMNS="${COLUMNS:-$(tput cols 2>/dev/null || echo 100)}" dashboard 2>&1 || true)"
    [ "$stop" -eq 0 ] || break
    printf '\033[H%s\n\033[0J' "$frame"
    sleep "$iv" || true
  done
}

dashboard() {
  resolve_dir; need_init
  local m2="$DIR/.m2herd" B="" D="" G="" Y="" RD="" C="" M="" R="" cols=80
  # colors on a tty, plain when piped; M2HERD_FORCE_TTY=1 keeps colors when the
  # frame is captured by --watch (which redraws it on a real tty).
  if { [ -t 1 ] || [ "${M2HERD_FORCE_TTY:-}" = "1" ]; } && command -v tput >/dev/null 2>&1; then
    B="$(tput bold 2>/dev/null || true)"; D="$(tput dim 2>/dev/null || true)"
    G="$(tput setaf 2 2>/dev/null || true)"; Y="$(tput setaf 3 2>/dev/null || true)"
    RD="$(tput setaf 1 2>/dev/null || true)"; C="$(tput setaf 6 2>/dev/null || true)"
    M="$(tput setaf 5 2>/dev/null || true)"
    R="$(tput sgr0 2>/dev/null || true)"
    cols="${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}"
  fi
  # colorize a table block AFTER width-alignment so padding stays correct:
  # state words get their color, ANSI added post-join.
  paint_states() {
    if [ -n "$R" ]; then
      sed -e "s/ active /${G} active ${R}/g" -e "s/ archived/${D} archived${R}/g" \
          -e "s/ done / ${G}done${R} /g" -e "s/ working / ${Y}working${R} /g" \
          -e "s/ failed / ${RD}failed${R} /g" -e "s/ spawned / ${Y}spawned${R} /g"
    else cat; fi
  }
  # header: m2herd · <repo> ── ● <status> · drift ✓|◐  + goal / done_when / budget rows
  local goal st dw sdot dmark
  goal="$(jq -r 'if (.goal//"")=="" then "(none)" else .goal end' "$(OV)")"
  st="$(jq -r '.status//"active"' "$(OV)")"
  dw="$(jq -r 'if (.done_when//"")=="" then "(not coached)" else .done_when end' "$(OV)")"
  local scol=""
  if drift_report >/dev/null; then dmark="${G}✓${R}"; else dmark="${Y}◐${R}"; fi
  case "$st" in active) sdot="${G}●${R}"; scol="$G" ;; paused) sdot="${Y}●${R}"; scol="$Y" ;; *) sdot="●" ;; esac
  printf '%sm2herd%s · %s%s%s ── %s %s%s%s · drift %s\n' "$B$C" "$R" "$B" "$(basename "$DIR")" "$R" "$sdot" "$scol" "$st" "$R" "$dmark"
  printf '%sgoal:%s      %s\n' "$D" "$R" "$goal"
  printf '%sdone_when:%s %s\n' "$D" "$R" "$dw"
  budget_row
  settings_row | while IFS= read -r line; do [ -n "$line" ] && printf '%s%s%s\n' "$D" "$line" "$R"; done
  update_row "$Y" "$R"
  echo
  # the self-prompt (same code path as `next`) — bold magenta prefix
  local nx; nx="$(next_cmd)"
  printf '%sNEXT:%s%s\n' "$B$M" "$R" "${nx#NEXT:}"
  echo
  # AREAS + WORKERS: side-by-side on a wide tty (>=100 cols), stacked otherwise
  local ablock wblock=""
  ablock="$(render_areas)"
  if [ "$(jq -r '(.workers//[])|length' "$(OV)")" -gt 0 ]; then wblock="$(render_workers)"; fi
  if [ -n "$wblock" ] && [ "$cols" -ge 100 ]; then
    paste -d $'\t' <(printf '%s\n' "$ablock") <(printf '%s\n' "$wblock") \
      | awk -F'\t' '{printf "%-52s %s\n", $1, $2}' | paint_states
  else
    printf '%s\n' "$ablock" | paint_states
    if [ -n "$wblock" ]; then echo; printf '%s\n' "$wblock" | paint_states; fi
  fi
  # OPEN QUESTIONS (only when non-empty)
  if [ "$(jq -r '(.open_questions//[])|length' "$(OV)")" -gt 0 ]; then
    echo
    printf '%sOPEN QUESTIONS%s\n' "$B" "$R"
    jq -r '(.open_questions//[])[] | "  - " + .' "$(OV)"
  fi
  # NOTES tail: last 5 content lines below the marker; ISO timestamps rendered
  # local + human-short (HH:MM today, "Mon D HH:MM" otherwise), dimmed.
  echo
  printf '%sNOTES%s (last 5)\n' "$B" "$R"
  local tail5 line iso rest ep hum today
  tail5="$(live_tail "$m2/NOTES.md" | awk 'NF' | tail -5)"
  today="$(date +%Y-%m-%d)"
  if [ -n "$tail5" ]; then
    printf '%s\n' "$tail5" | while IFS= read -r line; do
      case "$line" in
        "- ["*Z"]"*)
          iso="${line#- [}"; iso="${iso%%]*}"; rest="${line#*\] }"
          ep="$(epoch_of "$iso")"
          if [ "${ep:-0}" -gt 0 ] 2>/dev/null; then
            if [ "$(fmt_epoch "$ep" %Y-%m-%d)" = "$today" ]; then hum="$(fmt_epoch "$ep" %H:%M)"; else hum="$(fmt_epoch "$ep" '%b %-d %H:%M')"; fi
            printf '  - %s[%s]%s %s\n' "$D" "$hum" "$R" "$rest"
          else printf '  %s\n' "$line"; fi ;;
        *) printf '  %s\n' "$line" ;;
      esac
    done
  else echo "  (empty)"; fi
  echo
  printf '%sread-only · steering: .m2herd/inbox/STEER.md%s\n' "$D" "$R"
}

# ---------- graph: the declared topology (.m2herd/graph.json) -----------------
# v2.3: the folder already held the context; now it holds the TOPOLOGY. m2herd.sh
# owns all graph REASONING (lint/show/next) and m2herd-up.sh shells out to
# `graph next` instead of reimplementing the walk — `next` is the seam.
#
# graph.json is READ-ONLY at runtime (contract §4): `init` seeds it once and
# nothing else here writes it. Topology edits ship as evolver proposals.
GRAPH()         { echo "$DIR/.m2herd/graph.json"; }
graph_seed_json() { jq -n '{schema_version: 1, updated_at: "1970-01-01T00:00:00Z", nodes: [], edges: []}'; }

# slice → state map from overview.json.workers[]; a node with no entry is pending
graph_state_map() {
  jq -c 'reduce ((.workers // [])[]) as $w ({};
           if (($w.slice | type) == "string") and ($w.slice != "")
           then .[$w.slice] = ($w.state // "pending") else . end)' "$(OV)"
}

# The single graph walker. Reads graph.json + the worker state map and emits one
# analysis object consumed by lint (errors/notes/sentences), show (nodes) and
# next (ready). Malformed JSON becomes an errors[] entry, never a crash.
graph_jq_program() { cat <<'JQ'
def ow: if (.owns | type) == "array" then [ .owns[] | select(type == "string") ] else [] end;

(if (.nodes | type) == "array" then .nodes else [] end) as $nodes
| (if (.edges | type) == "array" then .edges else [] end) as $edges
| [ $nodes[] | .id | select((type == "string") and (. != "")) ] as $ids
| [ $edges[] | select(.type == "depends_on")
    | select(((.from | type) == "string") and ((.to | type) == "string")) ] as $deps
| [ $deps[] | select((.from | IN($ids[])) and (.to | IN($ids[]))) ] as $kdeps
# adjacency over KNOWN depends_on edges: from → [to…] ("A depends on B" = A → B)
| (reduce $kdeps[] as $e ({}; .[$e.from] = (((.[$e.from] // []) + [$e.to]) | unique))) as $adj
# transitive closure by fixpoint (monotone, so it terminates even with cycles)
| ({r: $adj, ch: true}
   | until(.ch == false;
       (.r | with_entries(.value = ((.value + ([ .value[] | $adj[.] // [] ] | add // [])) | unique))) as $n
       | {r: $n, ch: ($n != .r)})
   | .r) as $reach
| [ $ids[] | select(. as $x | ($reach[$x] // []) | index($x)) ] as $cyclic
# one group per cycle: mutually reachable cyclic nodes (an SCC), deduped
| ([ $cyclic[] | . as $x
     | ([$x] + [ $cyclic[] | select(. as $y | (($reach[$x] // []) | index($y))
                                             and (($reach[$y] // []) | index($x))) ]) | unique ]
   | unique) as $sccs
| [ $sccs[] | . as $g | {group: $g, edges: [ $kdeps[] | select((.from | IN($g[])) and (.to | IN($g[]))) ]} ] as $cycles
| [ $cycles[] | select([ .edges[] | select(((.max_traversals | type) != "number") or (.max_traversals < 1)) ] | length > 0) ] as $bad_cycles
| [ $cycles[] | select([ .edges[] | select(((.max_traversals | type) != "number") or (.max_traversals < 1)) ] | length == 0) ] as $ok_cycles
# depth = 1 + max(depth of depends_on targets); |nodes| synchronous rounds
| (reduce range(0; ($ids | length)) as $_ (($ids | map({key: ., value: 0}) | from_entries);
     . as $lv | reduce $ids[] as $k (.; .[$k] = ([ ($adj[$k] // [])[] | ($lv[.] // 0) + 1 ] + [0] | max)))) as $level
| ([ $ids[] ] | group_by(.) | map(select(length > 1))) as $dups
| {
  errors: (
    $idErrors
    + (if (.schema_version | type) == "number" then [] else ["missing or non-numeric schema_version (expected 1)"] end)
    + (if (has("nodes") and ((.nodes | type) != "array")) then ["nodes must be an array"] else [] end)
    + (if (has("edges") and ((.edges | type) != "array")) then ["edges must be an array"] else [] end)
    + [ $nodes[] | select(((.id | type) != "string") or (.id == ""))
        | "nodes[] entry with a missing or non-string id: \(tojson | .[0:80])" ]
    + [ $dups[] | "duplicate nodes[].id: \(.[0]) (\(length) entries)" ]
    + [ $nodes[] | select((((.kind // "") | IN("slice", "gate", "human")) | not))
        | "node \(.id // "?"): kind \((.kind // null) | tojson) is not one of slice|gate|human" ]
    + [ $nodes[] | select(has("owns") and ((.owns | type) != "array"))
        | "node \(.id // "?"): owns must be an array of repo-relative paths" ]
    + [ range(0; ($edges | length)) as $i | $edges[$i]
        | select((((.type // null) | IN("depends_on", "caused")) | not))
        | "edges[\($i)]: unknown type \((.type // null) | tojson) (only depends_on, caused)" ]
    + [ range(0; ($edges | length)) as $i | $edges[$i]
        | select(((.from | type) != "string") or ((.from | IN($ids[])) | not))
        | "edges[\($i)]: from references unknown node id \((.from // null) | tojson)" ]
    + [ range(0; ($edges | length)) as $i | $edges[$i]
        | select(((.to | type) != "string") or ((.to | IN($ids[])) | not))
        | "edges[\($i)]: to references unknown node id \((.to // null) | tojson)" ]
    + [ range(0; ($edges | length)) as $i | $edges[$i]
        | select(has("max_traversals")
                 and (((.max_traversals | type) != "number")
                      or (.max_traversals < 0)
                      or ((.max_traversals | floor) != .max_traversals)))
        | "edges[\($i)]: max_traversals must be a non-negative integer (got \(.max_traversals | tojson))" ]
    + [ $bad_cycles[]
        | "cycle among depends_on edges where an edge omits max_traversals >= 1: \(.group | join(", ")) — declare a budget on every edge in the cycle or break it" ]
    + [ range(0; ($nodes | length)) as $i | range($i + 1; ($nodes | length)) as $j
        | ($nodes[$i]) as $A | ($nodes[$j]) as $B
        | (($A | ow) - (($A | ow) - ($B | ow))) as $both
        | select(($both | length) > 0)
        | select((((($reach[$A.id]) // []) | index($B.id)) or ((($reach[$B.id]) // []) | index($A.id))) | not)
        | "overlapping owns between \($A.id // "?") and \($B.id // "?") with no depends_on path between them: \($both | join(", ")) — parallel writers to the same path" ]
  ),
  notes: (
    (if ((.schema_version | type) == "number") and (.schema_version != 1)
     then ["schema_version \(.schema_version) is newer than this engine understands (1)"] else [] end)
    + [ $ok_cycles[] | "declared cycle — legal, every edge carries max_traversals >= 1: \(.group | join(" <-> "))" ]
    + [ range(0; ($edges | length)) as $i | $edges[$i]
        | select((.type == "depends_on") and ((.max_traversals | type) == "number") and (.max_traversals == 0))
        | "edges[\($i)]: max_traversals 0 — budget exhausted, \(.from) can never become ready while this edge exists" ]
    + [ $nodes[] | select((.kind // "") | IN("gate", "human"))
        | "node \(.id // "?") is kind \(.kind) — declared, never dispatched (reserved in v2.3)" ]
  ),
  # direction proofreading: reversing an edge is the likeliest authoring bug
  sentences: [ $deps[] | "\(.from) depends on \(.to) (\(.to) must finish first)" ],
  # READY (contract §5, verbatim): kind slice, own state not working|spawned|done,
  # every depends_on target done, no exhausted max_traversals budget.
  ready: ([ range(0; ($nodes | length)) as $i | ($nodes[$i]) as $n | (($n.id // "")) as $nid
            | select((($n.id | type) == "string") and ($nid != ""))
            | select(($n.kind // "") == "slice")
            | select((($states[$nid] // "pending") | IN("working", "spawned", "done")) | not)
            | select([ $deps[] | select(.from == $nid) ]
                     | all((($states[(.to // "")] // "pending") == "done") and ((.max_traversals // 1) >= 1)))
            | {id: $nid, level: ($level[$nid] // 0), i: $i} ]
          | sort_by(.level, .i) | map(.id)),
  nodes: ([ range(0; ($nodes | length)) as $i | ($nodes[$i]) as $n | (($n.id // "")) as $nid
            | {id: ($n.id // "?"), kind: ($n.kind // "?"), owns: ($n | ow),
               area: ($n.area // ""), summary: ($n.summary // ""),
               level: ($level[$nid] // 0), state: ($states[$nid] // "pending"),
               cyclic: (($cyclic | index($nid)) != null),
               deps: [ $deps[] | select(.from == $nid) | .to ], i: $i } ]
          | sort_by(.level, .i)),
  counts: {nodes: ($nodes | length), edges: ($edges | length)}
}
JQ
}

graph_analyze() {
  local gf prog id_errs="[]" id msg
  gf="$(GRAPH)"
  if ! jq -e 'type == "object"' "$gf" >/dev/null 2>&1; then
    jq -n '{errors: [".m2herd/graph.json is not valid JSON (or not a JSON object)"],
            notes: [], sentences: [], ready: [], nodes: [], counts: {nodes: 0, edges: 0}}'
    return 0
  fi
  # node ids obey the slice token rule — reuse validate_token (it exits 2, so run
  # it in a subshell and keep its message as the finding; no second validator)
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    if ! msg="$( ( validate_token "nodes[].id" "$id" ) 2>&1 )"; then
      id_errs="$(jq --arg m "$msg" '. + [$m]' <<<"$id_errs")"
    fi
  done < <(jq -r '(.nodes // [])[]? | (.id // "") | tostring' "$gf" 2>/dev/null || true)
  prog="$(graph_jq_program)"
  jq -c --argjson idErrors "$id_errs" --argjson states "$(graph_state_map)" "$prog" "$gf"
}

graph_lint() {
  resolve_dir; need_init
  if [ ! -f "$(GRAPH)" ]; then
    # §1: a missing graph.json is an error only for show/next — nothing to lint here
    echo "note: no .m2herd/graph.json — nothing to lint (seed it with: m2herd init --dir $DIR)"
    return 0
  fi
  local a n_err n_note out
  a="$(graph_analyze)"
  # accumulate then print once (a single write) so a downstream `grep -q`/`head`
  # closing the pipe early can't SIGPIPE us mid-report — same idiom as evolve proposals
  out="$(jq -r '(.errors[]? | "error: " + .), (.notes[]? | "note: " + .), (.sentences[]? | "edge: " + .)' <<<"$a")"
  n_err="$(jq -r '.errors | length' <<<"$a")"
  n_note="$(jq -r '.notes | length' <<<"$a")"
  if [ "$n_err" -gt 0 ]; then
    out="$out
  graph lint: INVALID — $n_err error(s), $n_note note(s) in .m2herd/graph.json"
    printf '%s\n' "$out"
    exit 2
  fi
  out="$out
  graph lint: ok — $(jq -r '.counts.nodes' <<<"$a") node(s), $(jq -r '.counts.edges' <<<"$a") edge(s), $n_note note(s)"
  printf '%s\n' "${out#$'\n'}"
}

# MACHINE seam: ready slice ids, one per line, nothing else. Errors go to stderr
# so stdout stays parseable by m2herd-up.sh.
graph_next() {
  resolve_dir; need_init
  [ -f "$(GRAPH)" ] || {
    echo "graph next: no such file: $DIR/.m2herd/graph.json (seed it with: m2herd init --dir $DIR)" >&2; exit 2; }
  local a
  a="$(graph_analyze)"
  if [ "$(jq -r '.errors | length' <<<"$a")" -gt 0 ]; then
    jq -r '.errors[] | "error: " + .' <<<"$a" >&2
    echo "graph next: invalid graph — run: m2herd graph lint --dir $DIR" >&2
    exit 2
  fi
  jq -r '.ready[]' <<<"$a"
}

# human render — read-only, hook/CI-safe, no --watch (the TUI owns the live view)
graph_show() {
  resolve_dir; need_init
  [ -f "$(GRAPH)" ] || {
    echo "graph show: no such file: $DIR/.m2herd/graph.json (seed it with: m2herd init --dir $DIR)" >&2; exit 2; }
  local a lvl out
  a="$(graph_analyze)"
  # one accumulated write (SIGPIPE-safe under a downstream `grep -q`), same as lint
  out="$(printf 'graph: %s node(s), %s edge(s) — %s' \
    "$(jq -r '.counts.nodes' <<<"$a")" "$(jq -r '.counts.edges' <<<"$a")" ".m2herd/graph.json")"
  if [ "$(jq -r '.errors | length' <<<"$a")" -gt 0 ]; then
    out="$out
$(jq -r '.errors[] | "! " + .' <<<"$a")
! invalid graph — run: m2herd graph lint --dir $DIR (render below is best-effort)"
  fi
  if [ "$(jq -r '.counts.nodes' <<<"$a")" -eq 0 ]; then
    printf '%s\n' "$out
  (no nodes declared yet — the topology still lives only in the orchestrator's head)"
    return 0
  fi
  local glyph id kind state flags owns deps
  while IFS= read -r lvl; do
    out="$out
$(printf 'level %s' "$lvl")"
    # jq emits one \x1f-joined record per node; bash does the column padding
    while IFS=$'\x1f' read -r glyph id kind state flags owns deps; do
      [ -n "$id" ] || continue
      out="$out
$(printf '  %s %-18s %-6s %-8s%s%s' "$glyph" "$id" "$kind" "$state" "$flags" "$owns")"
      [ -z "$deps" ] || out="$out
$(printf '      depends on -> %s' "$deps")"
    done < <(jq -r --argjson l "$lvl" '
      .nodes[] | select(.level == $l)
      | [ (if .state == "done" then "●"
           elif (.state | IN("working", "spawned")) then "◐"
           elif .state == "failed" then "✗" else "○" end),
          .id, .kind, .state,
          ((if (.kind | IN("gate", "human")) then "  [not dispatchable: " + .kind + "]" else "" end)
           + (if .cyclic then "  [in a declared cycle]" else "" end)),
          (if ((.owns | length) > 0) then "  owns: " + (.owns | join(", ")) else "" end),
          (.deps | join(", ")) ] | join("\u001f")' <<<"$a")
  done < <(jq -r '[.nodes[].level] | unique | .[]' <<<"$a")
  printf '%s\n' "$out
$(printf 'ready now: %s' "$(jq -r 'if (.ready | length) == 0 then "(nothing)" else (.ready | join(", ")) end' <<<"$a")")"
}

graph_cmd() {
  case "${GRAPH_ACTION:-}" in
    lint) graph_lint ;;
    show) graph_show ;;
    next) graph_next ;;
    *) echo "usage: m2herd.sh graph {lint|show|next} [--dir P]" >&2; exit 2 ;;
  esac
}

# ---------- evolve: continual-harness factory evolver -------------------------
# .m2herd/runs/ (written by m2herd-up.sh) → .m2herd/evolver/{signatures,proposals,LESSONS.md}
# Mechanical only — no LLM, no network; same doctrine as `next`. See
# .m2herd/dispatch/_evolver-contract.md for the binding file/format contract.
evolve_dirs() {
  RUNS_DIR="$DIR/.m2herd/runs"
  EVO_DIR="$DIR/.m2herd/evolver"
  mkdir -p "$EVO_DIR/signatures" "$EVO_DIR/proposals"
}

# --run <id|latest|current> (default: current, falling back to latest); prints
# the resolved run-id, or nothing if none can be found.
resolve_run_id() {
  local want="${RUN:-current}" id d
  case "$want" in
    latest)
      id=""; for d in "$RUNS_DIR"/r-*; do [ -e "$d" ] && id="${d##*/}"; done
      [ -z "$id" ] || printf '%s\n' "$id" ;;
    current|"")
      if [ -f "$RUNS_DIR/CURRENT" ] && [ -s "$RUNS_DIR/CURRENT" ]; then
        id="$(cat "$RUNS_DIR/CURRENT")"
        if [ -n "$id" ] && [ -d "$RUNS_DIR/$id" ]; then printf '%s' "$id"; return 0; fi
      fi
      id=""; for d in "$RUNS_DIR"/r-*; do [ -e "$d" ] && id="${d##*/}"; done
      [ -z "$id" ] || printf '%s\n' "$id" ;;
    *)
      validate_token "run id" "$want"
      [ -d "$RUNS_DIR/$want" ] && printf '%s' "$want" ;;
  esac
}

ensure_lessons_file() {
  local lf="$EVO_DIR/LESSONS.md"
  [ -f "$lf" ] || cat > "$lf" <<EOF
# Factory Lessons

Accepted lessons from the m2herd factory evolver. Do not hand-edit above the marker.

$MARKER
EOF
}
# append "- [ts] (<proposal-id>) [model=<m> agent=<a>] <lesson>" to LESSONS.md, once per
# proposal-id; the tag names what produced the evidence so a lesson learned under one
# model is reassessed, not blindly reused, under another ("-" when unknown).
# the dedup-check + append is a read-modify-write → serialized per the locking convention
append_lesson_once() { # append_lesson_once <pid> <lesson> [model] [agent]
  local pid="$1" lesson="$2" model="${3:-}" agent="${4:-}" lf
  [ -n "$lesson" ] || return 0
  ensure_lessons_file
  lf="$EVO_DIR/LESSONS.md"
  with_lock "$lf.lock" append_lesson_locked "$pid" "$lesson" "$lf" "$model" "$agent"
}
append_lesson_locked() {
  live_tail "$3" | grep -qF "($1)" && return 0
  printf -- '- [%s] (%s) [model=%s agent=%s] %s\n' "$(ts)" "$1" "${4:--}" "${5:--}" "$2" >> "$3"
}

# kebab slug from a signature kind + its "slice:<name>" where field
slug_of() {
  printf '%s-%s' "$1" "$2" \
    | tr '[:upper:]_' '[:lower:]-' | tr -c 'a-z0-9-' '-' | tr -s '-' | sed -e 's/^-//' -e 's/-$//'
}

# write_proposal <id> <run> <kind> <target> <risk> <status> <lesson> <evidence> <model> <agent> <predicted>
# predicted = "<kind>@<where>" of the originating signature: the attempt's claim that this
# signature will not recur. applied_at is stamped by `apply`; outcome/outcome_run are filled
# by fold_outcomes — never here.
write_proposal() {
  cat > "$EVO_DIR/proposals/$1.md" <<EOF
---
id: $1
run: $2
kind: $3
target: $4
risk: $5
status: $6
lesson: $7
model: $9
agent: ${10}
predicted: ${11}
outcome: pending
outcome_run:
applied_at:
---

## Observed failure
$8

## Proposed change
Append this lesson to LESSONS.md so future dispatches carry it forward.

## Rollback
Remove the corresponding lesson line from .m2herd/evolver/LESSONS.md and reject this proposal.

## Acceptance check
Folded by the next \`evolve analyze\` whose run dispatched this slice after this lesson was
applied and ran it to done|failed: outcome fixed when the predicted signature is absent,
missed when it recurs.
EOF
}

# fold_outcomes <run-id> <signatures-file> <run.json>
# The attempt record (after SIM, arXiv 2611.18856): an APPLIED proposal predicts that its
# signature (kind@where) will not recur. A run can grade it only if it DISPATCHED the slice
# after the lesson was applied (that worker got the lessons pointer — lessons are read per
# dispatch, so the clock is the slice's status.json dispatched_at, not the run's created_at)
# and ran it to done|failed (an in-flight slice proves nothing). Recurs → missed, absent →
# fixed; the first qualifying run that is analyzed decides and a decided outcome is never
# rewritten. Legacy proposals without an `outcome:` key are never folded. Mechanical;
# idempotent; one lock per proposal.
fold_outcomes() {
  local run_id="$1" sig_file="$2" run_json="$3" f verdict fixed=0 missed=0
  for f in "$EVO_DIR"/proposals/*.md; do
    [ -f "$f" ] || continue
    verdict="$(with_lock "$f.lock" fold_one_locked "$f" "$run_id" "$sig_file" "$run_json")" || continue
    case "$verdict" in fixed) fixed=$((fixed + 1)) ;; missed) missed=$((missed + 1)) ;; esac
  done
  log "outcomes: $fixed fixed, $missed missed (applied lessons graded by this run)"
}
# fold_one_locked <proposal> <run-id> <sig-file> <run.json>
# runs under the proposal's lock: check + both writes are one critical section.
# prints fixed|missed when it decided, nothing when the proposal does not qualify.
fold_one_locked() {
  local f="$1" run_id="$2" sig_file="$3" run_json="$4"
  local applied_at predicted kind where slice status_f state dispatched_at
  [ "$(frontmatter_get "$f" status)" = "applied" ] || return 0
  [ "$(frontmatter_get "$f" outcome)" = "pending" ] || return 0     # legacy (no key) and decided: skip
  applied_at="$(frontmatter_get "$f" applied_at)"; [ -n "$applied_at" ] || return 0
  predicted="$(frontmatter_get "$f" predicted)"
  case "$predicted" in *@slice:*) : ;; *) return 0 ;; esac
  kind="${predicted%@*}"; where="${predicted##*@}"; slice="${where#slice:}"   # last '@': kinds may contain '@'
  # slices[] membership is also what keeps a worker-authored `where` from steering the path below
  jq -e --arg s "$slice" 'any(.slices[]?; . == $s)' "$run_json" >/dev/null 2>&1 || return 0
  status_f="$(dirname "$run_json")/slices/$slice/status.json"
  state="$(jq -r '.state // empty' "$status_f" 2>/dev/null || true)"
  case "$state" in done|failed) : ;; *) return 0 ;; esac
  dispatched_at="$(jq -r '.dispatched_at // empty' "$status_f" 2>/dev/null || true)"
  # ISO-8601 UTC sorts lexically; equal timestamps do not qualify (strictly before)
  { [ -n "$dispatched_at" ] && [ "$applied_at" \< "$dispatched_at" ]; } || return 0
  # A failures.json entry stamped at/before this dispatch belongs to an EARLIER attempt in the same
  # slice dir (pre-archive trace dirs; m2herd-up now moves them to attempts/). An entry without
  # `at` cannot be dated and counts as recurrence. Mechanical signatures describe the dir as it is now.
  # outcome_run is written before outcome: a crash in between leaves `pending`, which the next
  # analyze re-grades and overwrites; the reverse order would leave a decided outcome with no run.
  if jq -e --arg k "$kind" --arg w "$where" --arg d "$dispatched_at" \
       'any(.[]?; .kind==$k and .where==$w and ((.at // "") == "" or .at > $d))' "$sig_file" >/dev/null 2>&1
  then set_frontmatter_locked "$f" outcome_run "$run_id" && set_frontmatter_locked "$f" outcome missed && echo missed
  else set_frontmatter_locked "$f" outcome_run "$run_id" && set_frontmatter_locked "$f" outcome fixed && echo fixed; fi
}

# ---------- metrics.json: what the declared topology actually cost -------------
# .m2herd/runs/<run-id>/metrics.json, written by `evolve analyze`. Every number
# comes from the EXISTING status.json fields — no new writer — and nothing is
# fabricated: a slice without collected_at reports null, never 0.
#
#   wall_clock_seconds   max(collected_at) - min(dispatched_at) over the run
#   worker_seconds_sum   Σ per-slice (collected_at - dispatched_at), nulls skipped
#   parallel_efficiency  worker_seconds_sum / wall_clock_seconds (1.0 == fully serial)
#   critical_path        longest depends_on chain by summed duration, execution order
#   idle_gap_seconds     this slice's dispatched_at minus the LATEST collected_at
#                        among its depends_on targets = time lost to hand-ordering
write_run_metrics() {
  local run_id="$1" run_dir="$2" run_json="$3"
  local recs="[]" slice sf disp coll de ce tok cost deps='{}' cyc='[]' hasgraph=false ga tmp
  while IFS= read -r slice; do
    [ -n "$slice" ] || continue
    sf="$run_dir/slices/$slice/status.json"
    [ -f "$sf" ] || continue    # dispatched but no status.json → already a signature; no numbers to report
    disp="$(jq -r '(.dispatched_at // "") | tostring' "$sf" 2>/dev/null || true)"
    coll="$(jq -r '(.collected_at // "") | tostring' "$sf" 2>/dev/null || true)"
    de=0; ce=0
    [ -n "$disp" ] && de="$(epoch_of "$disp")"
    [ -n "$coll" ] && ce="$(epoch_of "$coll")"
    case "$de" in ''|*[!0-9]*) de=0 ;; esac
    case "$ce" in ''|*[!0-9]*) ce=0 ;; esac
    # unknown beats invented, same rule as the durations: a status.json with no usage
    # recorded (an agent whose transcript could not be read, or a runner that reports
    # none) stays null. A 0 would assert "this slice was free", which is a different
    # claim — and for a paid wave, a false one.
    tok="$(jq -r 'if (.tokens | type) == "number" then .tokens else "null" end' "$sf" 2>/dev/null || echo null)"
    cost="$(jq -r 'if (.cost_usd | type) == "number" then .cost_usd else "null" end' "$sf" 2>/dev/null || echo null)"
    case "$tok" in ''|*[!0-9]*) tok="null" ;; esac
    case "$cost" in ''|*[!0-9.]*) cost="null" ;; esac
    recs="$(jq --arg s "$slice" --argjson d "$de" --argjson c "$ce" \
               --argjson t "${tok:-null}" --argjson u "${cost:-null}" \
      '. + [{slice: $s,
             dispatched: (if $d > 0 then $d else null end),
             collected:  (if $c > 0 then $c else null end),
             tokens: $t, cost_usd: $u}]' <<<"$recs")"
  done < <(jq -r '.slices[]? // empty' "$run_json" 2>/dev/null || true)
  # topology, when declared: depends_on adjacency + the cyclic nodes, straight
  # from the graph walker (absent/unparseable graph.json → per-slice numbers only)
  if [ -f "$(GRAPH)" ] && jq -e 'type == "object"' "$(GRAPH)" >/dev/null 2>&1; then
    ga="$(graph_analyze)"
    deps="$(jq -c 'reduce (.nodes[]) as $n ({}; .[$n.id] = $n.deps)' <<<"$ga")"
    cyc="$(jq -c '[ .nodes[] | select(.cyclic) | .id ]' <<<"$ga")"
    hasgraph=true
  fi
  tmp="$(mktemp "$run_dir/.metrics.XXXXXX")"
  if jq -n --arg run_id "$run_id" --arg now "$(ts)" --argjson recs "$recs" \
        --argjson deps "$deps" --argjson cyc "$cyc" --argjson hasgraph "$hasgraph" '
    ($recs | map({key: .slice, value: .}) | from_entries) as $by
    | ($recs | map(select(.dispatched != null) | .dispatched) | min) as $minD
    | ($recs | map(select(.collected  != null) | .collected)  | max) as $maxC
    | (if ($minD == null) or ($maxC == null) then null else ($maxC - $minD) end) as $wall
    | ([ $recs[] | select((.dispatched != null) and (.collected != null)) | (.collected - .dispatched) ] | add // 0) as $sum
    | [ $recs[] | . as $r | (($deps[$r.slice]) // []) as $tg
        | {slice: $r.slice,
           seconds: (if ($r.dispatched != null) and ($r.collected != null)
                     then ($r.collected - $r.dispatched) else null end),
           idle_gap_seconds: (
             # unknown beats invented: any missing timestamp among the targets → null
             if (($tg | length) == 0) or ($r.dispatched == null) then null
             elif ([ $tg[] | (($by[.].collected) // null) ] | any(. == null)) then null
             else ($r.dispatched - ([ $tg[] | $by[.].collected ] | max)) end),
           tokens: $r.tokens, cost_usd: $r.cost_usd} ] as $slices
    | ($slices | map({key: .slice, value: (.seconds // 0)}) | from_entries) as $dur
    | ($recs | map(.slice)) as $ids
    # longest chain by summed duration. Edges inside a declared cycle are dropped
    # (a cycle has no longest path) and only slices IN THIS RUN can carry duration.
    | (reduce $ids[] as $k ({};
         .[$k] = [ (($deps[$k]) // [])[] | select(IN($ids[]))
                   | select(((IN($cyc[])) and ($k | IN($cyc[]))) | not) ])) as $dadj
    | (reduce range(0; ($ids | length)) as $_ (($ids | map({key: ., value: null}) | from_entries);
         . as $b
         | reduce $ids[] as $k (.;
             ([ (($dadj[$k]) // [])[] | $b[.] | select(. != null) ] | max_by(.v)) as $best
             | .[$k] = (if $best == null
                        then {v: (($dur[$k]) // 0), path: [$k]}
                        else {v: ((($dur[$k]) // 0) + $best.v), path: ($best.path + [$k])} end)))) as $best
    | ([ $best[] | select(. != null) ] | max_by(.v)) as $cp
    | {run_id: $run_id, computed_at: $now,
       wall_clock_seconds: $wall,
       worker_seconds_sum: $sum,
       parallel_efficiency: (if ($wall == null) or ($wall <= 0) then null
                             else ((($sum / $wall) * 1000) | round) / 1000 end),
       critical_path:         (if $hasgraph then (($cp.path) // []) else [] end),
       critical_path_seconds: (if $hasgraph then (($cp.v) // 0)   else 0  end),
       slices: $slices}' > "$tmp"
  then mv "$tmp" "$run_dir/metrics.json"; else rm -f "$tmp"; return 1; fi
  log "metrics → .m2herd/runs/$run_id/metrics.json ($(jq -r '.slices | length' "$run_dir/metrics.json") slice(s))"
}

evolve_analyze() {
  resolve_dir; need_init; evolve_dirs
  if [ ! -d "$RUNS_DIR" ] || [ -z "$(ls -d "$RUNS_DIR"/r-* 2>/dev/null)" ]; then
    log "no run traces at .m2herd/runs/ yet — dispatch a herd first (m2herd-up dispatch)"
    return 0
  fi
  local run_id; run_id="$(resolve_run_id || true)"
  if [ -z "$run_id" ]; then
    log "no matching run found for --run ${RUN:-current}"
    return 0
  fi
  local run_dir="$RUNS_DIR/$run_id" run_json="$RUNS_DIR/$run_id/run.json"
  local sig_file="$EVO_DIR/signatures/$run_id.json"
  local sigs="[]" slices slice sdir status_f report_f fail_f model agent

  slices="$(jq -r '.slices[]? // empty' "$run_json" 2>/dev/null || true)"
  while IFS= read -r slice; do
    [ -n "$slice" ] || continue
    sdir="$run_dir/slices/$slice"
    status_f="$sdir/status.json"; report_f="$sdir/report.md"; fail_f="$sdir/failures.json"
    if [ ! -d "$sdir" ] || [ ! -f "$status_f" ]; then
      sigs="$(jq --arg w "slice:$slice" --arg e "status.json missing for dispatched slice $slice" \
        '. + [{kind:"missing_status", severity:"medium", where:$w, evidence:$e, confidence:"medium", source:"mechanical", model:null, agent:null}]' <<<"$sigs")"
      continue
    fi
    # model/agent: copied from status.json, null when absent — never fabricated
    model="$(jq -r '.model // empty' "$status_f" 2>/dev/null || true)"
    agent="$(jq -r '.agent // empty' "$status_f" 2>/dev/null || true)"
    if jq -e '.state=="failed"' "$status_f" >/dev/null 2>&1; then
      sigs="$(jq --arg w "slice:$slice" --arg e "status.json state=failed for slice $slice" --arg m "$model" --arg a "$agent" \
        '. + [{kind:"slice_failed", severity:"high", where:$w, evidence:$e, confidence:"high", source:"mechanical",
               model:(if $m=="" then null else $m end), agent:(if $a=="" then null else $a end)}]' <<<"$sigs")"
    fi
    if [ ! -s "$report_f" ]; then
      sigs="$(jq --arg w "slice:$slice" --arg e "report.md missing or empty for slice $slice" --arg m "$model" --arg a "$agent" \
        '. + [{kind:"missing_report", severity:"medium", where:$w, evidence:$e, confidence:"medium", source:"mechanical",
               model:(if $m=="" then null else $m end), agent:(if $a=="" then null else $a end)}]' <<<"$sigs")"
    fi
    if [ -s "$fail_f" ]; then
      sigs="$(jq --slurpfile extra "$fail_f" --arg m "$model" --arg a "$agent" \
        '. + ([$extra[0][]? | {kind, severity, where, evidence, at, confidence:"high", source:"failures.json",
               model:(if $m=="" then null else $m end), agent:(if $a=="" then null else $a end)}])' <<<"$sigs")"
    fi
  done <<<"$slices"

  local sig_tmp; sig_tmp="$(mktemp "$EVO_DIR/signatures/.sig.XXXXXX")"
  if printf '%s' "$sigs" | jq '.' > "$sig_tmp"; then mv "$sig_tmp" "$sig_file"; else rm -f "$sig_tmp"; return 1; fi
  local n; n="$(jq 'length' <<<"$sigs")"
  log "wrote signatures → .m2herd/evolver/signatures/$run_id.json ($n signature(s))"

  local today created=0 i kind where evidence slice_name slug pid lesson seen_pids="" dup sig_model sig_agent
  today="$(date -u +%Y-%m-%d)"
  if [ "$n" -gt 0 ]; then
    for i in $(seq 0 $((n - 1))); do
      kind="$(jq -r ".[$i].kind" <<<"$sigs")"
      where="$(jq -r ".[$i].where" <<<"$sigs")"
      evidence="$(jq -r ".[$i].evidence" <<<"$sigs")"
      sig_model="$(jq -r ".[$i].model // empty" <<<"$sigs")"
      sig_agent="$(jq -r ".[$i].agent // empty" <<<"$sigs")"
      slice_name="${where#slice:}"
      slug="$(slug_of "$kind" "$slice_name")"
      pid="${today}-${run_id}-${slug}"
      # distinct signatures may share (kind, slice) — suffix the within-pass ordinal so
      # every signature gets its own proposal file and re-runs regenerate the SAME ids
      dup="$(printf '%s' "$seen_pids" | grep -cxF "$pid" || true)"   # -F: ids contain dots — never regex-match
      seen_pids="$seen_pids$pid
"
      [ "$dup" -gt 0 ] && pid="$pid-$((dup + 1))"
      if [ ! -f "$EVO_DIR/proposals/$pid.md" ]; then
        evidence="$(printf '%s' "$evidence" | tr '\n' ' ')"
        lesson="signature $kind at $where: $evidence"
        write_proposal "$pid" "$run_id" "memory" ".m2herd/evolver/LESSONS.md" "low" "proposed" "$lesson" "$evidence" \
          "$sig_model" "$sig_agent" "$kind@$where"
        created=$((created + 1))
      fi
    done
  fi
  log "proposals: $created new (re-run is idempotent — keyed on proposal-id)"
  fold_outcomes "$run_id" "$sig_file" "$run_json"
  # the AUDIT obligation: a graph that cannot be measured cannot be justified
  write_run_metrics "$run_id" "$run_dir" "$run_json"
}

evolve_proposals() {
  resolve_dir; need_init; evolve_dirs
  local files f id kind risk status outcome out
  files="$(ls -1 "$EVO_DIR"/proposals/*.md 2>/dev/null | sort || true)"
  if [ -z "$files" ]; then log "no proposals yet — run: m2herd evolve analyze"; return 0; fi
  # accumulate then print once (a single write) so a downstream `grep -q`/`head`
  # closing the pipe early can't SIGPIPE us mid-loop
  out="$(printf '%-46s %-16s %-6s %-9s %s' "id" "kind" "risk" "status" "outcome")"
  while IFS= read -r f; do
    id="$(frontmatter_get "$f" id)"; kind="$(frontmatter_get "$f" kind)"
    risk="$(frontmatter_get "$f" risk)"; status="$(frontmatter_get "$f" status)"
    outcome="$(frontmatter_get "$f" outcome)"; [ -n "$outcome" ] || outcome="-"   # "-": legacy, no attempt record
    out="$out
$(printf '%-46s %-16s %-6s %-9s %s' "$id" "$kind" "$risk" "$status" "$outcome")"
  done <<< "$files"
  printf '%s\n' "$out"
}

evolve_show() {
  resolve_dir; need_init; evolve_dirs
  [ -n "$TEXT" ] || { echo "evolve show needs a proposal id: m2herd evolve show <id>" >&2; exit 2; }
  # token has no '/' or '..' → resolved path stays under .m2herd/evolver/proposals/
  validate_token "proposal id" "$TEXT"
  local f="$EVO_DIR/proposals/$TEXT.md"
  [ -f "$f" ] || { echo "no such proposal: $TEXT" >&2; exit 1; }
  cat "$f"
}

evolve_apply() {
  resolve_dir; need_init; evolve_dirs
  [ -n "$TEXT" ] || { echo "evolve apply needs a proposal id: m2herd evolve apply <id>" >&2; exit 2; }
  # token has no '/' or '..' → resolved path stays under .m2herd/evolver/proposals/
  validate_token "proposal id" "$TEXT"
  local f="$EVO_DIR/proposals/$TEXT.md"
  [ -f "$f" ] || { echo "no such proposal: $TEXT" >&2; exit 1; }
  local kind target status lesson model agent
  kind="$(frontmatter_get "$f" kind)"; target="$(frontmatter_get "$f" target)"
  status="$(frontmatter_get "$f" status)"; lesson="$(frontmatter_get "$f" lesson)"
  model="$(frontmatter_get "$f" model)"; agent="$(frontmatter_get "$f" agent)"
  if [ "$status" = "applied" ]; then log "already applied: $TEXT"; return 0; fi
  case "$kind" in
    memory|policy)
      append_lesson_once "$TEXT" "$lesson" "$model" "$agent"
      set_status "$f" "applied"; set_frontmatter "$f" applied_at "$(ts)"
      log "applied $TEXT → lesson recorded in .m2herd/evolver/LESSONS.md"
      ;;
    template)
      case "$target" in
        .m2herd/*) : ;;
        *) echo "evolve apply: template target must be under .m2herd/ (got: $target) — refusing" >&2; exit 1 ;;
      esac
      append_lesson_once "$TEXT" "$lesson" "$model" "$agent"
      set_status "$f" "applied"; set_frontmatter "$f" applied_at "$(ts)"
      log "applied $TEXT (template target: $target)"
      ;;
    repo)
      if [ "$ACK_REPO" -eq 1 ]; then
        set_status "$f" "applied"; set_frontmatter "$f" applied_at "$(ts)"
        log "applied $TEXT (--ack-repo) — repo target was NOT edited: $target"
      else
        log "repo-kind proposal — NOT auto-editing $target"
        log "recommendation: open a branch, apply by hand from .m2herd/evolver/proposals/$TEXT.md; re-run 'evolve apply $TEXT --ack-repo' once done"
      fi
      ;;
    *) echo "evolve apply: unknown kind '$kind' in $TEXT" >&2; exit 1 ;;
  esac
}

evolve_reject() {
  resolve_dir; need_init; evolve_dirs
  [ -n "$TEXT" ] || { echo "evolve reject needs a proposal id: m2herd evolve reject <id>" >&2; exit 2; }
  # token has no '/' or '..' → resolved path stays under .m2herd/evolver/proposals/
  validate_token "proposal id" "$TEXT"
  local f="$EVO_DIR/proposals/$TEXT.md"
  [ -f "$f" ] || { echo "no such proposal: $TEXT" >&2; exit 1; }
  set_status "$f" "rejected"
  log "rejected $TEXT"
}

# ---------- eval + loop: locked judge, scored attempts, best patch -------------
# The eval/loop layer is the objective optimization seam: an agent/command may
# change code in an isolated worktree, but the approved eval lives in the main
# .m2herd fabric and is checksummed before every run.
eval_dir() { echo "$DIR/.m2herd/evals"; }
loop_dir() { echo "$DIR/.m2herd/loops"; }

hash_file() { # hash_file <path>
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  else shasum -a 256 "$1" | awk '{print $1}'; fi
}

eval_require_slice() {
  [ -n "$SLICE" ] || { echo "$CMD $EVAL_ACTION needs --slice S" >&2; exit 2; }
  validate_token "slice" "$SLICE"
}

loop_require_run() {
  [ -n "$RUN" ] || { echo "loop $LOOP_ACTION needs --run ID" >&2; exit 2; }
  validate_token "run id" "$RUN"
}

eval_draft() {
  resolve_dir; need_init; eval_require_slice
  [ -n "$EVAL_CMD" ] || { echo "eval draft needs --cmd C" >&2; exit 2; }
  local d; d="$(eval_dir)/draft/$SLICE"
  mkdir -p "$d"
  jq -n --arg slice "$SLICE" --arg cmd "$EVAL_CMD" --arg ts "$(ts)" \
    '{schema_version:1, slice:$slice, created_at:$ts, cmd:$cmd,
      contract:"Run in an isolated attempt worktree. Print JSON with numeric score, optional passed/failed/regressions/hard_failed; non-JSON falls back to exit-code scoring."}' \
    > "$d/eval.json"
  log "draft eval → .m2herd/evals/draft/$SLICE/eval.json"
}

eval_approve() {
  resolve_dir; need_init; eval_require_slice
  local src dst sum
  src="$(eval_dir)/draft/$SLICE/eval.json"; dst="$(eval_dir)/approved/$SLICE"
  [ -f "$src" ] || { echo "no draft eval for $SLICE (run: m2herd eval draft --slice $SLICE --cmd ...)" >&2; exit 1; }
  mkdir -p "$dst"
  chmod u+w "$dst/eval.json" "$dst/APPROVED.sha256" 2>/dev/null || true
  cp "$src" "$dst/eval.json"
  sum="$(hash_file "$dst/eval.json")"
  printf '%s  eval.json\n' "$sum" > "$dst/APPROVED.sha256"
  chmod a-w "$dst/eval.json" "$dst/APPROVED.sha256" 2>/dev/null || true
  log "approved eval → .m2herd/evals/approved/$SLICE/ (sha256 $sum)"
}

eval_verify_approved() { # eval_verify_approved <slice>
  local slice="$1" d json sum want
  d="$(eval_dir)/approved/$slice"; json="$d/eval.json"
  [ -f "$json" ] || { echo "no approved eval for $slice (run: m2herd eval approve --slice $slice)" >&2; exit 1; }
  [ -f "$d/APPROVED.sha256" ] || { echo "approved eval for $slice has no checksum: $d/APPROVED.sha256" >&2; exit 1; }
  want="$(awk '{print $1}' "$d/APPROVED.sha256")"
  sum="$(hash_file "$json")"
  [ "$sum" = "$want" ] || { echo "approved eval checksum mismatch for $slice (expected $want, got $sum)" >&2; exit 1; }
}

eval_status() {
  resolve_dir; need_init; eval_require_slice
  local base draft approved
  base="$(eval_dir)"; draft="$base/draft/$SLICE/eval.json"; approved="$base/approved/$SLICE/eval.json"
  if [ -f "$draft" ]; then echo "draft:    .m2herd/evals/draft/$SLICE/eval.json"; else echo "draft:    missing"; fi
  if [ -f "$approved" ]; then
    eval_verify_approved "$SLICE"
    echo "approved: .m2herd/evals/approved/$SLICE/eval.json"
  else echo "approved: missing"; fi
}

eval_cmd_for_slice() { jq -r '.cmd // empty' "$(eval_dir)/approved/$1/eval.json"; }

run_attempt_command() { # run_attempt_command <round> <cwd> <cmd> <log>
  local round="$1" cwd="$2" cmd="$3" logf="$4"
  ( cd "$cwd" && M2HERD_LOOP_ROUND="$round" bash -lc "$cmd" ) >"$logf" 2>&1
}

run_eval_command() { # run_eval_command <round> <cwd> <cmd> <stdout> <stderr>
  local round="$1" cwd="$2" cmd="$3" outf="$4" errf="$5"
  ( cd "$cwd" && M2HERD_LOOP_ROUND="$round" bash -lc "$cmd" ) >"$outf" 2>"$errf"
}

score_from_eval() { # score_from_eval <stdout> <exit-code> <score-json-out>
  local stdout="$1" rc="$2" out="$3"
  if jq -e 'type=="object" and (.score|type=="number")' "$stdout" >/dev/null 2>&1; then
    jq --argjson rc "$rc" '. + {exit_code:$rc}' "$stdout" > "$out"
  else
    jq -n --argjson rc "$rc" \
      '{score:(if $rc == 0 then 1 else 0 end), passed:(if $rc == 0 then 1 else 0 end),
        failed:(if $rc == 0 then 0 else 1 end), hard_failed:($rc != 0), exit_code:$rc,
        notes:"eval did not emit JSON score; used exit-code fallback"}' > "$out"
  fi
}

score_value() { jq -r '.score' "$1"; }
score_hard_failed() { jq -e '(.hard_failed // false) == true' "$1" >/dev/null 2>&1; }
score_gt() { jq -n --argjson a "$1" --argjson b "$2" -e '$a > $b' >/dev/null; }

loop_run() {
  resolve_dir; need_init
  [ -n "$SLICE" ] || { echo "loop run needs --slice S" >&2; exit 2; }
  validate_token "slice" "$SLICE"
  [ -n "$ATTEMPT_CMD" ] || { echo "loop run needs --attempt-cmd C" >&2; exit 2; }
  case "$ROUNDS" in ''|*[!0-9]*) echo "loop run --rounds must be a positive integer" >&2; exit 2 ;; esac
  [ "$ROUNDS" -ge 1 ] || { echo "loop run --rounds must be >= 1" >&2; exit 2; }
  git -C "$DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "loop run needs a git repository" >&2; exit 1; }
  eval_verify_approved "$SLICE"

  local rid root rounds_dir wtroot eval_cmd best_score best_round best_patch i wt rd score rc hard patch
  rid="l-$(date -u +%Y%m%dT%H%M%SZ)-$SLICE-$$"
  root="$(loop_dir)/$rid"; rounds_dir="$root/rounds"; wtroot="$root/worktrees"
  mkdir -p "$rounds_dir" "$wtroot"
  eval_cmd="$(eval_cmd_for_slice "$SLICE")"
  jq -n --arg id "$rid" --arg slice "$SLICE" --arg ts "$(ts)" --argjson rounds "$ROUNDS" \
        --arg attempt "$ATTEMPT_CMD" --arg eval "$eval_cmd" \
    '{schema_version:1, run_id:$id, slice:$slice, created_at:$ts, state:"running",
      rounds_requested:$rounds, attempt_cmd:$attempt, eval_cmd:$eval, best_round:null,
      best_score:null, best_patch:null, rounds:[]}' > "$root/run.json"

  best_score="-1000000000"; best_round=""; best_patch=""
  for i in $(seq 1 "$ROUNDS"); do
    rd="$rounds_dir/$i"; wt="$wtroot/round-$i"; mkdir -p "$rd"
    log "loop $rid round $i/$ROUNDS"
    git -C "$DIR" worktree add --detach "$wt" HEAD >"$rd/worktree.log" 2>&1
    set +e
    run_attempt_command "$i" "$wt" "$ATTEMPT_CMD" "$rd/attempt.log"
    rc=$?
    set -e
    printf '%s\n' "$rc" > "$rd/attempt.exit"
    set +e
    run_eval_command "$i" "$wt" "$eval_cmd" "$rd/eval.stdout" "$rd/eval.stderr"
    rc=$?
    set -e
    printf '%s\n' "$rc" > "$rd/eval.exit"
    score_from_eval "$rd/eval.stdout" "$rc" "$rd/score.json"
    git -C "$wt" diff --binary > "$rd/patch.diff"
    score="$(score_value "$rd/score.json")"; hard=false
    if score_hard_failed "$rd/score.json"; then hard=true; fi
    patch="$rd/patch.diff"
    jq --argjson round "$i" --arg wt "$wt" --arg patch "$patch" --argjson score "$score" --argjson hard "$hard" \
      '.rounds += [{round:$round, worktree:$wt, patch:$patch, score:$score, hard_failed:$hard}]' \
      "$root/run.json" > "$root/run.json.tmp" && mv "$root/run.json.tmp" "$root/run.json"
    if [ "$hard" = false ] && [ -s "$patch" ] && score_gt "$score" "$best_score"; then
      best_score="$score"; best_round="$i"; best_patch="$patch"
    fi
    git -C "$DIR" worktree remove --force "$wt" >/dev/null 2>&1 || true
  done

  if [ -n "$best_round" ]; then
    jq --arg br "$best_round" --argjson bs "$best_score" --arg bp "$best_patch" --arg ts "$(ts)" \
      '.state="scored" | .completed_at=$ts | .best_round=($br|tonumber) | .best_score=$bs | .best_patch=$bp' \
      "$root/run.json" > "$root/run.json.tmp" && mv "$root/run.json.tmp" "$root/run.json"
    log "best round $best_round score $best_score → .m2herd/loops/$rid/rounds/$best_round/patch.diff"
  else
    jq --arg ts "$(ts)" '.state="no_promotable_patch" | .completed_at=$ts' "$root/run.json" > "$root/run.json.tmp" && mv "$root/run.json.tmp" "$root/run.json"
    log "no promotable patch (all rounds hard-failed or produced empty diffs)"
  fi
}

resolve_loop_run_id() {
  if [ -n "$RUN" ]; then validate_token "run id" "$RUN"; printf '%s' "$RUN"; return 0; fi
  local d id=""; for d in "$(loop_dir)"/l-*; do [ -d "$d" ] && id="${d##*/}"; done
  printf '%s' "$id"
}

loop_status() {
  resolve_dir; need_init
  local rid f; rid="$(resolve_loop_run_id)"
  [ -n "$rid" ] || { echo "no loop runs yet" >&2; exit 1; }
  f="$(loop_dir)/$rid/run.json"
  [ -f "$f" ] || { echo "no such loop run: $rid" >&2; exit 1; }
  jq -r '"run: \(.run_id)\nslice: \(.slice)\nstate: \(.state)\nbest: \(.best_round // "-") score=\(.best_score // "-") patch=\(.best_patch // "-")\nrounds:\n" + ([.rounds[]? | "  \(.round): score=\(.score) hard_failed=\(.hard_failed)"] | join("\n"))' "$f"
}

loop_promote() {
  resolve_dir; need_init; loop_require_run
  git -C "$DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "loop promote needs a git repository" >&2; exit 1; }
  [ -z "$(git -C "$DIR" status --porcelain)" ] || { echo "refusing to promote into a dirty worktree" >&2; exit 1; }
  local f patch
  f="$(loop_dir)/$RUN/run.json"
  [ -f "$f" ] || { echo "no such loop run: $RUN" >&2; exit 1; }
  patch="$(jq -r '.best_patch // empty' "$f")"
  [ -n "$patch" ] && [ -s "$patch" ] || { echo "loop run has no best patch to promote: $RUN" >&2; exit 1; }
  git -C "$DIR" apply "$patch"
  jq --arg ts "$(ts)" '.state="promoted" | .promoted_at=$ts' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
  log "promoted best patch from $RUN"
}

eval_cmd_group() {
  case "$EVAL_ACTION" in
    draft) eval_draft ;;
    approve) eval_approve ;;
    status) eval_status ;;
    *) echo "usage: m2herd.sh eval {draft|approve|status} --slice S [--cmd C]" >&2; exit 2 ;;
  esac
}

gate_cmd() {
  resolve_dir; need_init
  local py; py="$(dirname "$(self_path)")/m2herd-gate"
  if [ "$CMD" = "triage" ]; then set -- triage; else set --; fi
  exec python3 "$py" --dir "$DIR" "$@" ${GATE_ARGS[@]+"${GATE_ARGS[@]}"}
}

loop_cmd_group() {
  case "$LOOP_ACTION" in
    run) loop_run ;;
    status) loop_status ;;
    promote) loop_promote ;;
    *) echo "usage: m2herd.sh loop {run|status|promote} ..." >&2; exit 2 ;;
  esac
}

# ---------- reap: close panes of finished workers ------------------------------
# A pane worker that reached done|failed keeps its claude/codex TUI session
# alive — an idle process still holding an API connection slot. reap closes
# those panes mechanically and clears the pane_id bookkeeping in overview.json.
# Safety mirrors m2herd-up.sh: NEVER $SELF (unknown self = fail safe, skip),
# never a pane whose LIVE agent_status is still "working" (state mismatch —
# collect first), headless workers untouched (no pane to close). A pane that is
# still in the ROOM but no longer runs an agent is the NORMAL finished case and
# gets closed; only a pane absent from the room is "gone" (bookkeeping only).
#
# Self resolution (same idiom as m2herd-up.sh): walk THIS process's ancestry
# and match agent-binary ancestors' cwd against `herdr agent list`. Ambiguous
# or unreachable → $SELF stays EMPTY = UNKNOWN, and maybe_self() treats
# unknown as "could be me".
# ---------- room listing: the pane source of truth -----------------------------
# `herdr agent list` knows only panes that STILL RUN AN AGENT. A finished
# worker's TUI exits, the pane loses its agent and drops out of that listing —
# while the pane itself stays in the room. Observing reap against `agent list`
# therefore reads "gone" for exactly the panes it is supposed to close: reap
# then cleared the pane_id bookkeeping to "-" and moved on, and since no worker
# row pointed at that pane any more, no later reap could ever find it. The leak
# was one-way, and it is why a room fills up with idle panes while
# `m2herd next` reports nothing to reap (measured 2026-09-07: 37 panes in the
# room, 3 with an agent).
#
# `herdr pane list` is the room itself and carries agent_status per pane, so it
# answers both questions at once. Older herdr builds without it fall back to
# `agent list` — degraded exactly as before, never worse.
room_panes() {
  local out
  out="$(herdr pane list 2>/dev/null \
    | jq -c '[.result.panes[]? | {pane_id, agent_status: (.agent_status // "unknown")}]' 2>/dev/null || true)"
  case "${out:-}" in
    ""|"[]"|null) : ;;
    *) printf '%s' "$out"; return 0 ;;
  esac
  herdr agent list 2>/dev/null \
    | jq -c '[.result.agents[]? | {pane_id, agent_status: (.agent_status // "unknown")}]' 2>/dev/null \
    || printf '[]'
}

# Observed status of ONE pane in a room listing. "gone" means absent from the
# ROOM — not merely "no agent runs there", which is the normal finished state.
pane_obs() {  # $1 = room listing json, $2 = pane id
  jq -r --arg p "$2" '[.[] | select(.pane_id==$p) | (.agent_status // "unknown")][0] // "gone"' <<<"$1"
}

SELF=""
resolve_self() {
  SELF=""
  local agents pid=$$ hops=0 comm cwd ppid n
  agents="$(herdr agent list 2>/dev/null | jq -c '[.result.agents[]? | {pane_id, cwd}]' 2>/dev/null || true)"
  if [ -z "$agents" ] || [ "$agents" = "[]" ] || [ "$agents" = "null" ]; then
    return 0   # fleet unreachable or no agents — $SELF stays unknown
  fi
  while [ "$hops" -lt 15 ]; do
    comm="$(ps -o comm= -p "$pid" 2>/dev/null | tr -d ' ' || true)"
    cwd="$(readlink "/proc/$pid/cwd" 2>/dev/null || true)"
    if [ -n "$cwd" ]; then
      case "$comm" in
        *claude*|*codex*|*cursor*|*opencode*|*hermes*)
          n="$(printf '%s' "$agents" | jq -r --arg c "$cwd" '[.[] | select(.cwd==$c)] | length' 2>/dev/null || echo 0)"
          if [ "${n:-0}" -eq 1 ]; then
            SELF="$(printf '%s' "$agents" | jq -r --arg c "$cwd" \
              '[.[] | select(.cwd==$c)] | first | .pane_id // empty' 2>/dev/null || true)"
            return 0
          elif [ "${n:-0}" -gt 1 ]; then
            log "! self resolution ambiguous: $n agents share cwd $cwd — \$SELF stays unknown (fail safe)"
            return 0
          fi
          ;;
      esac
    fi
    ppid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ' || true)"
    [ -n "$ppid" ] || break
    [ "$ppid" -le 1 ] 2>/dev/null && break
    pid="$ppid"; hops=$((hops + 1))
  done
  return 0
}
maybe_self() {
  if [ -z "$SELF" ]; then
    log "! \$SELF unresolved — treating pane $1 as possibly-self (fail safe)"
    return 0
  fi
  [ "$1" = "$SELF" ]
}

# count of finished pane workers whose pane still exists in the fleet — the
# `next` reap rung; 0 when herdr is absent/unreachable (nothing actionable)
reapable_count() {
  command -v herdr >/dev/null 2>&1 || { echo 0; return 0; }
  local room panes
  room="$(room_panes)"
  [ -n "$room" ] && [ "$room" != "[]" ] || { echo 0; return 0; }
  panes="$(jq -c '[.[].pane_id]' <<<"$room" 2>/dev/null || echo '[]')"
  jq -r --argjson p "$panes" '
    [ (.workers//[])[]
      | select((.state//"")=="done" or (.state//"")=="failed")
      | select((.mode//"tui")!="headless")
      | select(((.pane_id//"") != "") and ((.pane_id//"") != "-"))
      | select(.pane_id | IN($p[])) ] | length' "$(OV)" 2>/dev/null || echo 0
}

reap_cmd() {
  resolve_dir; need_init
  command -v herdr >/dev/null 2>&1 || { log "reap: herdr not on PATH — no panes to close"; return 0; }
  local room; room="$(room_panes)"
  [ -n "$room" ] || { log "reap: herdr server unreachable — no panes to close"; return 0; }
  resolve_self
  local closed=0 gone=0 skipped=0 slice state pane mode obs
  # the jq snapshot streams from the pre-rewrite inode; ov_put's atomic rename
  # inside the loop cannot corrupt this read
  while IFS=$'\x1f' read -r slice state pane mode; do
    [ -n "$slice" ] || continue
    case "$state" in done|failed) : ;; *) continue ;; esac
    if [ "$mode" = "headless" ] || [ "$pane" = "-" ] || [ -z "$pane" ]; then continue; fi
    obs="$(pane_obs "$room" "$pane")"
    if [ "$obs" = "gone" ]; then
      if [ "$DRYRUN" -eq 1 ]; then
        log "reap: would clear pane bookkeeping for $slice (pane $pane already gone)"
      else
        ov_put --arg s "$slice" '.workers = [ .workers[] | if .slice==$s then .pane_id="-" else . end ]'
        log "reap: pane $pane already gone — cleared bookkeeping for $slice"
      fi
      gone=$((gone + 1)); continue
    fi
    if [ "$obs" = "working" ]; then
      log "reap: SKIP $slice — pane $pane still working (state=$state mismatch; collect first)"
      skipped=$((skipped + 1)); continue
    fi
    if maybe_self "$pane"; then
      log "reap: SKIP $slice — pane $pane is (or could be) \$SELF"
      skipped=$((skipped + 1)); continue
    fi
    if [ "$DRYRUN" -eq 1 ]; then
      log "reap: would close pane $pane ($slice, state=$state, observed=$obs)"
    else
      herdr pane close "$pane" >/dev/null 2>&1 || true   # already-gone is fine
      ov_put --arg s "$slice" '.workers = [ .workers[] | if .slice==$s then .pane_id="-" else . end ]'
      log "reap: closed pane $pane ($slice, state=$state)"
    fi
    closed=$((closed + 1))
  done < <(jq -r '(.workers//[])[] | [.slice, (.state//"?"), (.pane_id//""), (.mode//"tui")] | join("\u001f")' "$(OV)")
  local suffix=""; [ "$DRYRUN" -eq 1 ] && suffix=" (dry-run — nothing touched)"
  log "reap: $closed closed, $gone already gone, $skipped skipped$suffix"
}

# ---------- doctor: one command answering "why is it not working" -------------
# Each check prints ok|warn|FAIL|note + a one-line remedy. Exit 1 iff any FAIL
# (warns don't fail). FAIL is reserved for hard breakage: jq/git missing, herdr
# installed but its server dead, a PATH symlink whose target file is gone, and
# fabric drift. Environment nits (herdr not installed, hooks/statusline not
# registered, node/go absent) are warns/notes — the fabric still works degraded.
doctor_cmd() {
  DIR="$(cd "$DIR" 2>/dev/null && pwd)" || { echo "no such dir: $DIR" >&2; exit 1; }
  local fails=0 warns=0 settings="$HOME/.claude/settings.json"
  d_ok()   { printf '  ok    %s\n' "$*"; }
  d_note() { printf '  note  %s\n' "$*"; }
  d_warn() { printf '  warn  %s\n' "$*"; warns=$((warns + 1)); }
  d_fail() { printf '  FAIL  %s\n' "$*"; fails=$((fails + 1)); }
  echo "m2herd doctor — $DIR"

  # core tools (doctor itself must not die on missing jq — it reports it)
  if command -v jq  >/dev/null 2>&1; then d_ok "jq present"
  else d_fail "jq missing — install it (apt/brew install jq); every fabric write needs it"; fi
  if command -v git >/dev/null 2>&1; then d_ok "git present"
  else d_fail "git missing — install it; worker dispatch needs worktrees/branches"; fi

  # herdr: absent → graceful skip (headless workers still work); present+dead server → FAIL
  if command -v herdr >/dev/null 2>&1; then
    if herdr status >/dev/null 2>&1; then d_ok "herdr on PATH + server responds"
    else d_fail "herdr on PATH but server not responding — start the herdr app/server"; fi
  else
    d_warn "herdr not on PATH — pane workers unavailable (headless still works); skipping server check"
  fi

  # PATH symlinks: missing → warn; target file gone → FAIL; target in a
  # different repo than this engine → warn (stale-symlink detection)
  local engine name link tgt tgt_repo
  engine="$(engine_repo 2>/dev/null || true)"
  for name in m2herd m2herd-up; do
    link="$(command -v "$name" 2>/dev/null || true)"
    if [ -z "$link" ]; then
      d_warn "$name not on PATH — run: scripts/install.sh (symlinks into ~/.local/bin)"
      continue
    fi
    tgt="$(resolve_link "$link")"
    if [ ! -f "$tgt" ]; then
      d_fail "$name → $tgt is gone (dangling symlink) — re-run: scripts/install.sh"
      continue
    fi
    tgt_repo="$(cd "$(dirname "$tgt")/.." 2>/dev/null && pwd || true)"
    if [ -n "$engine" ] && [ -n "$tgt_repo" ] && [ "$tgt_repo" != "$engine" ]; then
      d_warn "$name points at another repo ($tgt) — stale symlink? this engine: $engine"
    else
      d_ok "$name on PATH → $tgt"
    fi
  done

  # node (the m2herd-budget.js PostToolUse hook runs under node)
  if command -v node >/dev/null 2>&1; then d_ok "node present (budget hook can run)"
  else d_warn "node missing — m2herd-budget.js hook inert; install node for budget sensing"; fi

  # hooks registered in ~/.claude/settings.json — keyed on FILENAME (commands
  # embed node/nvm paths that change across upgrades; see install.sh)
  if [ -f "$settings" ]; then
    local h missing=""
    for h in m2herd-session.sh m2herd-precompact.sh m2herd-budget.js; do
      grep -q "$h" "$settings" 2>/dev/null || missing="$missing $h"
    done
    if [ -z "$missing" ]; then d_ok "m2herd hooks registered in ~/.claude/settings.json"
    else d_warn "hooks not registered:$missing — run: scripts/install.sh"; fi
  else
    d_warn "no ~/.claude/settings.json — Claude Code not set up here? run: scripts/install.sh"
  fi

  # statusline/ctx bridge: WRITER registered (statusLine key) + a fresh (≤30 min)
  # bridge file — both, or budget sensing is dead
  local bf="" fresh=0 mt
  bf="$(newest_bridge_file)"
  if [ -n "$bf" ]; then
    mt="$(file_mtime "$bf")"
    [ $(( $(date -u +%s) - mt )) -le 1800 ] && fresh=1
  fi
  if grep -q '"statusLine"' "$settings" 2>/dev/null && [ "$fresh" -eq 1 ]; then
    d_ok "statusline bridge registered + fresh $(basename "$bf") ($(bridge_pct "$bf")% used)"
  else
    d_warn "budget sensing dead — register scripts/ctx-bridge.sh as statusline (needs a statusLine entry in ~/.claude/settings.json writing $BRIDGE_DIR/claude-ctx-<session>.json)"
  fi

  # fabric in the target dir + drift
  if [ -f "$DIR/.m2herd/overview.json" ]; then
    if command -v jq >/dev/null 2>&1; then
      if drift_report >/dev/null 2>&1; then d_ok ".m2herd/ present, overview.json matches context/ tree"
      else d_fail ".m2herd/ drifted — run: m2herd sync --dir $DIR"; fi
    else
      d_warn ".m2herd/ present but jq missing — cannot drift-check"
    fi
  else
    d_warn "no .m2herd/ at $DIR — bootstrap it: m2herd boot --dir $DIR"
  fi

  # go toolchain: optional (tier-3 TUI only) — note, never a warn/FAIL
  if command -v go >/dev/null 2>&1; then d_note "go toolchain present — m2herd-tui buildable (optional)"
  else d_note "go toolchain absent — m2herd-tui (optional) unavailable; bash dashboard still works"; fi

  echo
  if [ "$fails" -gt 0 ]; then
    echo "doctor: $fails FAIL, $warns warn — fix the FAIL lines above"
    exit 1
  fi
  echo "doctor: healthy ($warns warn)"
}

# ---------- selftest: tmpdir end-to-end ---------------------------------------
selftest() {
  need_jq
  # tmpdir fixtures have no machineroom; suppress the room nudge so the other
  # next-cases stay assertable (the room case is verified live, not here).
  export M2HERD_SKIP_ROOM_CHECK=1
  local self ov rc lp1 lp2
  self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
  # td/td2/td3 stay global (NOT local): the EXIT trap fires after this function
  # returns, so locals would already be gone — all three are registered here
  td="$(mktemp -d)"; td2=""; td3=""
  trap 'rm -rf "$td" ${td2:+"$td2"} ${td3:+"$td3"}' EXIT
  echo "selftest: workdir $td"
  # bridge isolation: the budget rung/row must not see the REAL /tmp bridge
  # files of whatever Claude session happens to be running this selftest
  mkdir -p "$td/bridge"; export M2HERD_BRIDGE_DIR="$td/bridge"
  step() { echo "+ m2herd.sh $*"; "$self" "$@" >/dev/null || { echo "selftest FAIL at: $*" >&2; exit 1; }; }
  fail() { echo "selftest FAIL: $*" >&2; exit 1; }

  # end-to-end: init → note → refile → sync → status → resume
  step init --dir "$td" --goal "selftest goal"
  step init --dir "$td"                          # idempotent re-init (must not clobber the goal)
  step note --dir "$td" "first note for demo"
  step refile --dir "$td" --area demo
  step sync --dir "$td"
  step status --dir "$td"
  step resume --dir "$td"

  ov="$td/.m2herd/overview.json"
  jq -e '
    (.goal=="selftest goal") and (.status=="active")
    and (.updated_at|type=="string" and length>0)
    and (.areas|type=="array") and (.workers|type=="array")
    and (.notes_file==".m2herd/NOTES.md") and (.resume_file==".m2herd/RESUME.md")
    and (.done_when=="") and (.open_questions==[])
    and (.areas[0].name=="demo")
  ' "$ov" >/dev/null || { cat "$ov" >&2; fail "overview.json schema assert"; }
  grep -q "first note for demo" "$td/.m2herd/context/demo/context.md" \
    || fail "note was not refiled into context/demo/context.md"
  if live_tail "$td/.m2herd/NOTES.md" | grep -q '[^[:space:]]'; then
    fail "NOTES.md live section not reset after refile"
  fi
  grep -qxF '.m2herd/' "$td/.gitignore" || fail ".m2herd/ not gitignored"
  [ -f "$td/.m2herd/inbox/STEER.md" ] || fail "init did not scaffold inbox/STEER.md"
  [ -f "$td/.m2herd/settings.json" ] || fail "init did not seed settings.json"
  # graph seed: empty topology, schema_version 1 — and NEVER overwritten by a re-init
  [ -f "$td/.m2herd/graph.json" ] || fail "init did not seed graph.json"
  jq -e '(.schema_version==1) and (.nodes==[]) and (.edges==[]) and (.updated_at|type=="string")' \
    "$td/.m2herd/graph.json" >/dev/null || fail "graph.json seed schema assert"
  jq '.nodes=[{id:"seedcheck",kind:"slice",owns:[]}]' "$td/.m2herd/graph.json" > "$td/.m2herd/graph.json.t" \
    && mv "$td/.m2herd/graph.json.t" "$td/.m2herd/graph.json"
  step init --dir "$td"
  jq -e '.nodes[0].id=="seedcheck"' "$td/.m2herd/graph.json" >/dev/null \
    || fail "init overwrote an existing graph.json (must be idempotent)"
  graph_seed_json > "$td/.m2herd/graph.json"

  # config: defaults, get/set round-trip, validation, missing-file fallback, JSON routing, locked writers
  [ "$("$self" config get workers.agent --dir "$td")" = "claude" ] || fail "config get: default workers.agent"
  rm -f "$td/.m2herd/settings.json"
  [ "$("$self" config get workers.max --dir "$td")" = "3" ] || fail "config get: missing settings.json should return defaults"
  printf '{not json\n' > "$td/.m2herd/settings.json"
  [ "$("$self" config get workers.agent --dir "$td")" = "claude" ] || fail "config get: invalid settings.json should return defaults"
  step config set workers.agent codex --dir "$td"
  [ "$("$self" config get workers.agent --dir "$td")" = "codex" ] || fail "config set/get workers.agent round-trip"
  grep -q '^\* workers.agent=codex$' <<<"$("$self" config list --dir "$td")" || fail "config list did not mark non-default workers.agent"
  rc=0; "$self" config set workers.agent bogus --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "config set invalid enum exited $rc (want 2)"
  step config set workers.max 5 --dir "$td"
  # v1 schema completion: base/model strings, settle/wait numerics with floors
  [ "$("$self" config get workers.settle_seconds --dir "$td")" = "2" ] || fail "config get: default workers.settle_seconds"
  [ "$("$self" config get workers.wait_timeout_minutes --dir "$td")" = "30" ] || fail "config get: default workers.wait_timeout_minutes"
  step config set workers.base main --dir "$td"
  [ "$("$self" config get workers.base --dir "$td")" = "main" ] || fail "config set/get workers.base round-trip"
  step config set workers.model gpt-5.2-codex --dir "$td"
  [ "$("$self" config get workers.model --dir "$td")" = "gpt-5.2-codex" ] || fail "config set/get workers.model round-trip"
  step config set workers.settle_seconds 4 --dir "$td"
  [ "$("$self" config get workers.settle_seconds --dir "$td")" = "4" ] || fail "config set/get workers.settle_seconds round-trip"
  step config set workers.wait_timeout_minutes 45 --dir "$td"
  [ "$("$self" config get workers.wait_timeout_minutes --dir "$td")" = "45" ] || fail "config set/get workers.wait_timeout_minutes round-trip"
  rc=0; "$self" config set workers.settle_seconds -1 --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "config set workers.settle_seconds -1 exited $rc (want 2)"
  rc=0; "$self" config set workers.wait_timeout_minutes 0 --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "config set workers.wait_timeout_minutes 0 exited $rc (want 2)"
  # routing entries: optional runner (pane|headless) + model accepted; bogus runner rejected
  step config set routing '[{"pattern":"*.rs","agent":"codex","runner":"headless","model":"gpt-5.2"}]' --dir "$td"
  [ "$("$self" config get routing --dir "$td" | jq -r '.[0].runner')" = "headless" ] || fail "routing entry lost its runner field"
  rc=0; "$self" config set routing '[{"pattern":"*.rs","agent":"codex","runner":"bogus"}]' --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "config set routing with bogus runner exited $rc (want 2)"
  step config set routing '[{"pattern":"*.go","agent":"codex"},{"pattern":"docs/**","agent":"claude"}]' --dir "$td"
  [ "$("$self" config get routing --dir "$td" | jq 'length')" = "2" ] || fail "config set/get routing JSON array"
  "$self" config set orchestrator.agent cursor --dir "$td" >/dev/null 2>&1 & lp1=$!
  "$self" config set workers.runner headless --dir "$td" >/dev/null 2>&1 & lp2=$!
  wait "$lp1" || fail "concurrent config writer A exited non-zero"
  wait "$lp2" || fail "concurrent config writer B exited non-zero"
  [ "$("$self" config get orchestrator.agent --dir "$td")" = "cursor" ] || fail "concurrent config set lost orchestrator.agent"
  [ "$("$self" config get workers.runner --dir "$td")" = "headless" ] || fail "concurrent config set lost workers.runner"

  # next STEER case: live steering outranks coach-intent (done_when is still empty here)
  printf 'PAUSE everything please\n' >> "$td/.m2herd/inbox/STEER.md"
  # "triage" when m2herd-steer is on PATH (an installed machine), "drain" without it (CI)
  grep -qE '^NEXT: (drain|triage) steering' <<<"$("$self" next --dir "$td")" || fail "next(steer): want drain/triage-steering"
  keep_head "$td/.m2herd/inbox/STEER.md" > "$td/.m2herd/inbox/STEER.md.new" \
    && mv "$td/.m2herd/inbox/STEER.md.new" "$td/.m2herd/inbox/STEER.md"

  # next case 2: done_when empty → coach the intent
  grep -q '^NEXT: coach the intent' <<<"$("$self" next --dir "$td")" || fail "next(2): want coach-the-intent"
  jq '.done_when="demo context refiled and synced"' "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
  # next case 3: loose content below the NOTES.md marker → refile
  step note --dir "$td" "loose note awaiting refile"
  grep -q '^NEXT: refile notes' <<<"$("$self" next --dir "$td")" || fail "next(3): want refile-notes"
  step refile --dir "$td" --area demo

  # drift: mutate the tree → --check exits 3; plain sync repairs; --check then exits 0
  mkdir -p "$td/.m2herd/context/extra/deep"
  printf -- '---\narea: extra\nrelated: []\ndeep: ./deep/\nupdated: %s\n---\nextra area body\n' "$(ts)" \
    > "$td/.m2herd/context/extra/context.md"
  rc=0; "$self" sync --check --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 3 ] || fail "sync --check exited $rc on drifted tree (want 3)"
  # next case 1: drift outranks everything
  grep -q '^NEXT: context drift' <<<"$("$self" next --dir "$td")" || fail "next(1): want context-drift"
  step sync --dir "$td"
  rc=0; "$self" sync --check --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "sync --check exited $rc after repair (want 0)"

  # archive: distill + mark archived; deep/ untouched; survives sync; rendered as footer
  printf 'deep dive artifact\n' > "$td/.m2herd/context/extra/deep/artifact.txt"
  step archive --dir "$td" --area extra
  jq -e '.areas[] | select(.name=="extra") | .status=="archived"' "$ov" >/dev/null \
    || fail "overview.json area 'extra' not marked archived"
  grep -q '^status: archived' "$td/.m2herd/context/extra/context.md" \
    || fail "archived context.md header missing 'status: archived'"
  [ -f "$td/.m2herd/context/extra/deep/artifact.txt" ] || fail "archive touched deep/"
  step sync --dir "$td"
  jq -e '.areas[] | select(.name=="extra") | .status=="archived"' "$ov" >/dev/null \
    || fail "sync lost the archived status"
  grep -q '^archived: extra' <<<"$("$self" status --dir "$td")" || fail "status missing archived one-line footer"
  grep -q 'archived: extra' <<<"$("$self" resume --dir "$td")"  || fail "resume missing archived one-line footer"

  # gist: goal + ACTIVE areas only; --push degrades to print without $M2HERD_GIST_CMD
  grep -q "selftest goal" <<<"$("$self" gist --dir "$td")" || fail "gist missing the goal"
  if grep -q -- '- extra:' <<<"$("$self" gist --dir "$td")"; then fail "gist lists an archived area"; fi
  grep -q -- '- demo:' <<<"$("$self" gist --dir "$td")" || fail "gist missing the active area line"
  M2HERD_GIST_CMD='cat > /dev/null' "$self" gist --dir "$td" --push >/dev/null \
    || fail "gist --push via \$M2HERD_GIST_CMD"
  grep -q 'M2HERD_GIST_CMD not set' <<<"$("$self" gist --dir "$td" --push)" \
    || fail "gist --push without \$M2HERD_GIST_CMD should print with a note"

  # next case 5: open_questions outrank the steady state
  jq '.open_questions=["which DB backs the demo area?"]' "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
  grep -q '^NEXT: resolve open question: which DB' <<<"$("$self" next --dir "$td")" || fail "next(5): want open-question"
  jq '.open_questions=[]' "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
  # next case 5b: a failed worker outranks open questions and the steady state
  jq '.workers=[{slice:"sliceX", state:"failed", pane_id:"-", branch:"wip/m2herd-sliceX"}]' "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
  grep -q '^NEXT: worker sliceX failed — read dispatch/sliceX.out.md' <<<"$("$self" next --dir "$td")" \
    || fail "next(5b): want failed-worker line"
  jq '.workers=[]' "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
  # next case 6: nothing pending → compare and dispatch/finish; exactly one NEXT line
  grep -q '^NEXT: compare RESUME.md against goal/done_when' <<<"$("$self" next --dir "$td")" || fail "next(6): want compare/dispatch"
  [ "$("$self" next --dir "$td" | wc -l | tr -d ' ')" = "1" ] || fail "next printed more than one line"

  # next budget rung: fresh bridge file at 80% outranks everything below drift
  printf '{"used_pct": 80, "budget": 384000}\n' > "$td/bridge/claude-ctx-selftest.json"
  grep -q '^NEXT: context at 80% — offload: m2herd refile --area ' <<<"$("$self" next --dir "$td")" \
    || fail "next(budget): want context-offload line at 80%"
  rm -f "$td/bridge/claude-ctx-selftest.json"
  grep -q '^NEXT: compare RESUME.md' <<<"$("$self" next --dir "$td")" || fail "next(budget): rung did not clear with the bridge file"

  # pane_obs: the distinction the reap bug turned on. A pane that is still in
  # the ROOM but no longer runs an agent is NOT gone — it is exactly the
  # finished worker whose pane has to be closed. Pure function, no fleet needed.
  _room='[{"pane_id":"w1:p1","agent_status":"unknown"},{"pane_id":"w1:p2","agent_status":"working"}]'
  [ "$(pane_obs "$_room" "w1:p1")" = "unknown" ] \
    || fail "pane_obs: an agentless pane in the room must report its room status, not 'gone'"
  [ "$(pane_obs "$_room" "w1:p2")" = "working" ] \
    || fail "pane_obs: a working pane must stay working"
  [ "$(pane_obs "$_room" "w9:p9")" = "gone" ] \
    || fail "pane_obs: a pane absent from the room is gone"
  unset _room

  # reap: a done worker whose pane vanished → exit 0, bookkeeping cleared;
  # --dry-run touches nothing. Needs a live fleet — skipped gracefully without one.
  if command -v herdr >/dev/null 2>&1 && herdr status >/dev/null 2>&1; then
    jq '.workers=[{slice:"reapX", state:"done", pane_id:"pane-selftest-gone", branch:"wip/m2herd-reapX", mode:"tui"}]' \
      "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
    "$self" reap --dir "$td" --dry-run >/dev/null || fail "reap --dry-run exited non-zero"
    jq -e '.workers[0].pane_id=="pane-selftest-gone"' "$ov" >/dev/null || fail "reap --dry-run mutated overview.json"
    step reap --dir "$td"
    jq -e '.workers[0].pane_id=="-"' "$ov" >/dev/null || fail "reap did not clear the gone pane's bookkeeping"
    jq '.workers=[]' "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
  else
    echo "  (reap case skipped — herdr absent or server unreachable)"
  fi

  # dashboard: read-only render — NEXT line + area rows present, and NO writes to the fabric
  local before after dash
  before="$(find "$td/.m2herd" -type f -exec cksum {} + | sort)"
  dash="$("$self" dashboard --dir "$td")" || fail "dashboard exited non-zero"
  after="$(find "$td/.m2herd" -type f -exec cksum {} + | sort)"
  [ "$before" = "$after" ] || fail "dashboard WROTE to .m2herd/ (must be a pure renderer)"
  printf '%s\n' "$dash" | grep -q '^NEXT: ' || fail "dashboard missing the NEXT line"
  printf '%s\n' "$dash" | grep -q '^  demo .*active' || fail "dashboard missing the active area row"
  printf '%s\n' "$dash" | grep -q 'extra .*archived' || fail "dashboard missing the archived area row"
  printf '%s\n' "$dash" | grep -q '^m2herd · .* · drift' || fail "dashboard missing the boxed header line"
  printf '%s\n' "$dash" | grep -q '^settings: workers=codex/headless max=5 rules=2$' || fail "dashboard missing settings summary line"
  printf '%s\n' "$dash" | grep -q '^read-only · steering: .m2herd/inbox/STEER.md$' || fail "dashboard missing the footer"

  # locking: two concurrent overview.json writers must BOTH land (flock convention)
  "$self" refile --dir "$td" --area lockA >/dev/null 2>&1 & lp1=$!
  "$self" refile --dir "$td" --area lockB >/dev/null 2>&1 & lp2=$!
  wait "$lp1" || fail "concurrent writer A (refile lockA) exited non-zero"
  wait "$lp2" || fail "concurrent writer B (refile lockB) exited non-zero"
  jq -e 'any(.areas[]?; .name=="lockA") and any(.areas[]?; .name=="lockB")' "$ov" >/dev/null \
    || fail "concurrent locked writers lost an overview.json update"
  step sync --dir "$td"   # fold the new areas in so later drift checks stay clean

  # validation: traversal --area is rejected (one-line error, exit 2, nothing written)
  rc=0; "$self" refile --dir "$td" --area '../escape' >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "refile --area ../escape exited $rc (want 2)"
  [ ! -e "$td/.m2herd/escape" ] || fail "refile --area ../escape wrote outside context/"
  rc=0; "$self" archive --dir "$td" --area '../escape' >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "archive --area ../escape exited $rc (want 2)"

  # boot: non-git dir → colorful (but non-fatal) warning; still scaffolds + boots clean
  local boot_out
  td2="$(mktemp -d)"
  boot_out="$("$self" boot --dir "$td2" --goal "boot selftest goal" 2>&1)" || fail "boot exited non-zero on a non-git dir"
  printf '%s\n' "$boot_out" | grep -qi 'not a git repository' || fail "boot(non-git): missing warning text"
  printf '%s\n' "$boot_out" | grep -q 'git init' || fail "boot(non-git): warning missing the git-init recommendation"
  [ -f "$td2/.m2herd/overview.json" ] || fail "boot(non-git): did not scaffold .m2herd/"
  rm -rf "$td2"

  # boot: git-inited dir → no warning, still boots clean
  td3="$(mktemp -d)"
  ( cd "$td3" && git init -q )
  boot_out="$("$self" boot --dir "$td3" --goal "boot selftest goal" 2>&1)" || fail "boot exited non-zero on a git dir"
  if printf '%s\n' "$boot_out" | grep -qi 'not a git repository'; then fail "boot(git): unexpected warning on a real git repo"; fi
  [ -f "$td3/.m2herd/overview.json" ] || fail "boot(git): did not scaffold .m2herd/"
  rm -rf "$td3"

  # doctor: healthy fixture exits 0 (warns allowed, FAILs not); herdr checks
  # skip gracefully when herdr is absent from this machine's PATH
  local doc_out drc
  drc=0; doc_out="$("$self" doctor --dir "$td" 2>&1)" || drc=$?
  [ "$drc" -eq 0 ] || { printf '%s\n' "$doc_out" >&2; fail "doctor exited $drc on a healthy fixture (want 0)"; }
  printf '%s\n' "$doc_out" | grep -q 'jq present' || fail "doctor: missing the jq check line"
  printf '%s\n' "$doc_out" | grep -q '^doctor: healthy' || fail "doctor: missing the healthy summary line"
  if printf '%s\n' "$doc_out" | grep -q 'FAIL'; then fail "doctor reported FAIL on a healthy fixture"; fi

  # evolve: graceful no-op before any run trace exists
  grep -qi 'no run traces' <<<"$("$self" evolve analyze --dir "$td")" || fail "evolve analyze: missing graceful no-runs message"

  # evolve: fabricate .m2herd/runs/CURRENT + one run with one failed slice + failures.json
  local run_id run_dir sig_file prop_count prop_count2 pid_memory pid_other lesson_count
  run_id="r-$(date -u +%Y%m%dT%H%M%SZ)"
  run_dir="$td/.m2herd/runs/$run_id"
  mkdir -p "$run_dir/slices/demo-slice"
  printf '%s' "$run_id" > "$td/.m2herd/runs/CURRENT"
  jq -n --arg id "$run_id" --arg ts "$(ts)" --arg goal "selftest goal" \
    '{run_id:$id, created_at:$ts, goal:$goal, base:"main", slices:["demo-slice"]}' \
    > "$run_dir/run.json"
  printf 'worker report\n' > "$run_dir/slices/demo-slice/report.md"
  jq -n '{slice:"demo-slice", state:"failed", agent:"claude", runner:"pane", model:"",
          branch:"wip/m2herd-demo-slice", worktree:"", dispatched_at:"", collected_at:"", tokens:0, cost_usd:0}' \
    > "$run_dir/slices/demo-slice/status.json"
  jq -n '[{kind:"test_failure", severity:"high", where:"slice:demo-slice",
           evidence:"pnpm test failed", suspected_cause:"broke contract"}]' \
    > "$run_dir/slices/demo-slice/failures.json"

  step evolve analyze --dir "$td"
  sig_file="$td/.m2herd/evolver/signatures/$run_id.json"
  [ -f "$sig_file" ] || fail "evolve analyze did not write signatures/$run_id.json"
  jq -e 'length >= 2' "$sig_file" >/dev/null || fail "evolve analyze: expected >=2 signatures"
  prop_count="$(ls "$td/.m2herd/evolver/proposals"/*.md 2>/dev/null | wc -l | tr -d ' ')"
  [ "$prop_count" -ge 2 ] || fail "evolve analyze: expected >=2 proposals, got $prop_count"

  # idempotent re-run: no duplicate proposal files
  step evolve analyze --dir "$td"
  prop_count2="$(ls "$td/.m2herd/evolver/proposals"/*.md 2>/dev/null | wc -l | tr -d ' ')"
  [ "$prop_count2" = "$prop_count" ] || fail "evolve analyze re-run duplicated proposals ($prop_count -> $prop_count2)"

  grep -q "$run_id" <<<"$("$self" evolve proposals --dir "$td")" || fail "evolve proposals: missing run-derived ids"

  pid_memory="$(basename "$(ls "$td/.m2herd/evolver/proposals"/*.md | head -1)" .md)"
  pid_other="$(basename "$(ls "$td/.m2herd/evolver/proposals"/*.md | sed -n '2p')" .md)"
  grep -q '^kind: memory' <<<"$("$self" evolve show "$pid_memory" --dir "$td")" || fail "evolve show: missing expected frontmatter"

  # validation: traversal proposal ids are rejected before any path is resolved
  rc=0; "$self" evolve show '../../evolver/LESSONS' --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "evolve show traversal id exited $rc (want 2)"
  rc=0; "$self" evolve apply '../LESSONS' --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "evolve apply traversal id exited $rc (want 2)"
  rc=0; "$self" evolve reject '..' --dir "$td" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "evolve reject traversal id exited $rc (want 2)"

  step evolve apply "$pid_memory" --dir "$td"
  grep -qF "($pid_memory)" "$td/.m2herd/evolver/LESSONS.md" || fail "evolve apply: lesson not recorded in LESSONS.md"
  grep -q '^status: applied' "$td/.m2herd/evolver/proposals/$pid_memory.md" || fail "evolve apply: status not flipped to applied"

  # re-apply: idempotent, no duplicate lesson line
  step evolve apply "$pid_memory" --dir "$td"
  lesson_count="$(grep -cF "($pid_memory)" "$td/.m2herd/evolver/LESSONS.md")"
  [ "$lesson_count" = "1" ] || fail "evolve apply re-run duplicated the lesson line (count=$lesson_count)"

  step evolve reject "$pid_other" --dir "$td"
  grep -q '^status: rejected' "$td/.m2herd/evolver/proposals/$pid_other.md" || fail "evolve reject: status not flipped to rejected"

  # attempt record: proposals carry model/agent/predicted, lessons carry the model tag
  grep -q '^predicted: slice_failed@slice:demo-slice$' "$td/.m2herd/evolver/proposals/$pid_memory.md" \
    || fail "evolve analyze: proposal lacks predicted: <kind>@<where>"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid_memory.md" || fail "evolve analyze: new proposal not outcome: pending"
  grep -q '^agent: claude$' "$td/.m2herd/evolver/proposals/$pid_memory.md" || fail "evolve analyze: proposal lacks agent from status.json"
  grep -qF "($pid_memory) [model=- agent=claude] " "$td/.m2herd/evolver/LESSONS.md" || fail "evolve apply: lesson line lacks [model= agent=] tag"
  jq -e '.[0].agent=="claude" and .[0].model==null' "$sig_file" >/dev/null || fail "evolve analyze: signature lacks model/agent (null when empty)"
  jq -e '.[1].source=="failures.json" and .[1].agent=="claude" and .[1].model==null' "$sig_file" >/dev/null \
    || fail "evolve analyze: failures.json pass-through lacks model/agent"

  # outcome fold — helper fabricates a later run with one slice in a given state
  local run2="r-20991231T000001Z" run3="r-20991231T000002Z" run4="r-20991231T000003Z" pid3 legacy_pid
  local run5="r-20991231T000004Z" run6="r-20991231T000005Z" run7="r-20991231T000006Z" run8="r-20991231T000007Z" pid5
  local run9="r-20991231T000008Z" run10="r-20991231T000009Z" run11="r-20991231T000010Z" run12="r-20991231T000011Z"
  local run13="r-20991231T000012Z" run14="r-20991231T000013Z" pid9 pid11 pid13
  fab_run() { # fab_run <run-id> <slice> <state> [dispatched_at]  — default dispatched_at is far in the
    local d="$td/.m2herd/runs/$1"; mkdir -p "$d/slices/$2"   #   future, so an applied lesson qualifies for grading
    jq -n --arg id "$1" --arg ts "$(ts)" --arg s "$2" '{run_id:$id, created_at:$ts, goal:"g", base:"main", slices:[$s]}' > "$d/run.json"
    printf 'worker report\n' > "$d/slices/$2/report.md"
    jq -n --arg s "$2" --arg st "$3" --arg da "${4:-2099-01-01T00:00:00Z}" '{slice:$s, state:$st, agent:"codex", runner:"pane",
      model:"gpt-5", branch:"", worktree:"", dispatched_at:$da, collected_at:"", tokens:0, cost_usd:0}' > "$d/slices/$2/status.json"
  }
  # (c) a later run that did NOT list the slice in slices[] leaves the applied proposal pending —
  #     even with a stray done status.json for it in the run dir (membership, not the dir, decides)
  fab_run "$run2" "other-slice" "done"
  mkdir -p "$td/.m2herd/runs/$run2/slices/demo-slice"
  jq -n '{slice:"demo-slice", state:"done", dispatched_at:"2099-01-01T00:00:00Z"}' > "$td/.m2herd/runs/$run2/slices/demo-slice/status.json"
  step evolve analyze --run "$run2" --dir "$td"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid_memory.md" || fail "fold: run without the slice must leave outcome pending"
  # (a) the slice fails again → missed, stamped with the deciding run
  fab_run "$run3" "demo-slice" "failed"
  step evolve analyze --run "$run3" --dir "$td"
  grep -q '^outcome: missed$' "$td/.m2herd/evolver/proposals/$pid_memory.md" || fail "fold: recurring signature must mark outcome missed"
  grep -q "^outcome_run: $run3$" "$td/.m2herd/evolver/proposals/$pid_memory.md" || fail "fold: outcome_run not stamped with the deciding run"
  grep -q '^status: rejected$' "$td/.m2herd/evolver/proposals/$pid_other.md" || fail "fold: must not touch non-applied proposals"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid_other.md" || fail "fold: rejected proposal must stay pending"
  # (b) run3's own proposal, applied, is folded to fixed by run4 where the slice is clean
  pid3="$(basename "$(ls "$td/.m2herd/evolver/proposals"/*"$run3"*.md | head -1)" .md)"
  grep -q '^model: gpt-5$' "$td/.m2herd/evolver/proposals/$pid3.md" || fail "evolve analyze: proposal lacks model from status.json"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid3.md" || fail "fold: an unapplied proposal must not be graded"
  step evolve apply "$pid3" --dir "$td"
  grep -qF "($pid3) [model=gpt-5 agent=codex] " "$td/.m2herd/evolver/LESSONS.md" || fail "evolve apply: lesson tag missing model/agent values"
  grep -q '^applied_at: 20[0-9][0-9]-' "$td/.m2herd/evolver/proposals/$pid3.md" || fail "evolve apply: applied_at not stamped"
  # (e) a legacy proposal (pre-attempt-record frontmatter) is listed, applies, and is never folded
  legacy_pid="2026-01-01-r-20260101T000000Z-legacy-demo-slice"
  printf -- '---\nid: %s\nrun: r-20260101T000000Z\nkind: memory\ntarget: .m2herd/evolver/LESSONS.md\nrisk: low\nstatus: proposed\nlesson: legacy lesson\n---\n\n## Observed failure\nold\n' \
    "$legacy_pid" > "$td/.m2herd/evolver/proposals/$legacy_pid.md"
  step evolve apply "$legacy_pid" --dir "$td"
  grep -qF "($legacy_pid) [model=- agent=-] legacy lesson" "$td/.m2herd/evolver/LESSONS.md" || fail "evolve apply: legacy proposal lesson line wrong"
  grep -q '^applied_at:' "$td/.m2herd/evolver/proposals/$legacy_pid.md" && fail "evolve apply: legacy proposal must not gain an applied_at key"
  fab_run "$run4" "demo-slice" "done"
  step evolve analyze --run "$run4" --dir "$td"
  grep -q '^outcome: fixed$' "$td/.m2herd/evolver/proposals/$pid3.md" || fail "fold: absent signature must mark outcome fixed"
  grep -q "^outcome_run: $run4$" "$td/.m2herd/evolver/proposals/$pid3.md" || fail "fold: fixed outcome_run not stamped"
  grep -q "^outcome_run: $run3$" "$td/.m2herd/evolver/proposals/$pid_memory.md" || fail "fold: a decided outcome was rewritten by a later run"
  grep -q '^outcome:' "$td/.m2herd/evolver/proposals/$legacy_pid.md" && fail "fold: legacy proposal must not gain an outcome key"
  # (d) re-analyzing run3 — where pid3's signature recurs and run3 now qualifies — must NOT flip the decided fixed
  step evolve analyze --run "$run3" --dir "$td"
  grep -q '^outcome: fixed$' "$td/.m2herd/evolver/proposals/$pid3.md" || fail "fold: a decided outcome was rewritten (fixed → missed)"
  grep -q "^outcome_run: $run4$" "$td/.m2herd/evolver/proposals/$pid3.md" || fail "fold: re-run altered a decided outcome_run"
  # (f) an in-flight slice (state spawned) in the grading run proves nothing → pending
  fab_run "$run5" "demo-slice" "failed"
  step evolve analyze --run "$run5" --dir "$td"
  pid5="$(basename "$(ls "$td/.m2herd/evolver/proposals"/*"$run5"*.md | head -1)" .md)"
  step evolve apply "$pid5" --dir "$td"
  fab_run "$run6" "demo-slice" "spawned"
  step evolve analyze --run "$run6" --dir "$td"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid5.md" || fail "fold: in-flight slice must leave outcome pending"
  # (g) a slice DISPATCHED before the lesson was applied cannot grade it, even when done
  fab_run "$run7" "demo-slice" "done" "2000-01-01T00:00:00Z"
  step evolve analyze --run "$run7" --dir "$td"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid5.md" || fail "fold: slice dispatched before applied_at must not grade the lesson"
  # (g2) equal timestamps do not qualify (1 s granularity: apply + dispatch in the same second is ambiguous)
  local run7b="r-20991231T000006Zb" pid5_applied_at
  pid5_applied_at="$(frontmatter_get "$td/.m2herd/evolver/proposals/$pid5.md" applied_at)"
  fab_run "$run7b" "demo-slice" "done" "$pid5_applied_at"
  step evolve analyze --run "$run7b" --dir "$td"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid5.md" || fail "fold: dispatched_at equal to applied_at must not grade the lesson"
  # (g3) an applied proposal with a blank applied_at is never graded
  local pid_blank="2026-01-02-r-20260102T000000Z-blank-demo-slice"
  printf -- '---\nid: %s\nrun: r-20260102T000000Z\nkind: memory\ntarget: .m2herd/evolver/LESSONS.md\nrisk: low\nstatus: applied\nlesson: blank\nmodel: \nagent: \npredicted: slice_failed@slice:demo-slice\noutcome: pending\noutcome_run:\napplied_at:\n---\n\n## Observed failure\nx\n' \
    "$pid_blank" > "$td/.m2herd/evolver/proposals/$pid_blank.md"
  fab_run "$run8" "demo-slice" "done"
  step evolve analyze --run "$run8" --dir "$td"
  grep -q "^outcome_run: $run8$" "$td/.m2herd/evolver/proposals/$pid5.md" || fail "fold: qualifying later run did not grade the lesson"
  grep -q '^outcome: fixed$' "$td/.m2herd/evolver/proposals/$pid5.md" || fail "fold: clean later run must mark fixed"
  grep -q '^outcome: pending$' "$td/.m2herd/evolver/proposals/$pid_blank.md" || fail "fold: blank applied_at must never be graded"
  # (h) stale evidence: a failures.json entry dated at/before the grading dispatch belongs to an
  #     earlier attempt in the same slice dir and must NOT count as recurrence → fixed
  fab_run "$run9" "demo-slice" "failed"
  step evolve analyze --run "$run9" --dir "$td"
  pid9="$(basename "$(ls "$td/.m2herd/evolver/proposals"/*"$run9"*.md | head -1)" .md)"
  step evolve apply "$pid9" --dir "$td"
  fab_run "$run10" "demo-slice" "done"
  printf '[{"kind":"slice_failed","severity":"high","where":"slice:demo-slice","evidence":"attempt 1","at":"2098-12-31T23:59:59Z"}]' \
    > "$td/.m2herd/runs/$run10/slices/demo-slice/failures.json"
  step evolve analyze --run "$run10" --dir "$td"
  grep -q '^outcome: fixed$' "$td/.m2herd/evolver/proposals/$pid9.md" || fail "fold: failures.json entry dated before the dispatch must not count as recurrence"
  grep -q '^at: ' "$td/.m2herd/evolver/signatures/$run10.json" && fail "signatures: at must be a JSON field, not frontmatter"
  jq -e 'any(.[]; .source=="failures.json" and .at=="2098-12-31T23:59:59Z")' "$td/.m2herd/evolver/signatures/$run10.json" >/dev/null \
    || fail "evolve analyze: failures.json passthrough must keep the at timestamp"
  # (h2) a failures.json entry dated AFTER the dispatch is this attempt's evidence → missed
  fab_run "$run11" "demo-slice" "failed"
  step evolve analyze --run "$run11" --dir "$td"
  pid11="$(basename "$(ls "$td/.m2herd/evolver/proposals"/*"$run11"*.md | head -1)" .md)"
  step evolve apply "$pid11" --dir "$td"
  fab_run "$run12" "demo-slice" "done"
  printf '[{"kind":"slice_failed","severity":"high","where":"slice:demo-slice","evidence":"attempt 2","at":"2099-01-01T00:00:01Z"}]' \
    > "$td/.m2herd/runs/$run12/slices/demo-slice/failures.json"
  step evolve analyze --run "$run12" --dir "$td"
  grep -q '^outcome: missed$' "$td/.m2herd/evolver/proposals/$pid11.md" || fail "fold: failures.json entry dated after the dispatch must count as recurrence"
  # (h3) an entry without `at` (worker-authored, schema field optional) cannot be dated → counts
  fab_run "$run13" "demo-slice" "failed"
  step evolve analyze --run "$run13" --dir "$td"
  pid13="$(basename "$(ls "$td/.m2herd/evolver/proposals"/*"$run13"*.md | head -1)" .md)"
  step evolve apply "$pid13" --dir "$td"
  fab_run "$run14" "demo-slice" "done"
  printf '[{"kind":"slice_failed","severity":"high","where":"slice:demo-slice","evidence":"undated"}]' \
    > "$td/.m2herd/runs/$run14/slices/demo-slice/failures.json"
  step evolve analyze --run "$run14" --dir "$td"
  grep -q '^outcome: missed$' "$td/.m2herd/evolver/proposals/$pid13.md" || fail "fold: undated failures.json entry must count as recurrence"
  grep -q "^outcome_run: $run14$" "$td/.m2herd/evolver/proposals/$pid13.md" || fail "fold: outcome_run missing on undated-entry verdict"
  grep -q "^$pid3 .* applied *fixed$" <<<"$("$self" evolve proposals --dir "$td")" || fail "evolve proposals: outcome column missing 'fixed'"
  grep -q "^$legacy_pid .* applied *-$" <<<"$("$self" evolve proposals --dir "$td")" || fail "evolve proposals: legacy proposal must show '-' outcome"
  unset -f fab_run

  local resume_out; resume_out="$("$self" resume --dir "$td")"
  printf '%s\n' "$resume_out" | grep -q 'Recent factory lessons:' || fail "resume: missing 'Recent factory lessons:' section"

  # resume cap: >8 active areas → 8 rows + one rollup line; report stays ~40 lines;
  # lessons section survives the cap
  local i rlines
  for i in 1 2 3 4 5 6 7 8 9 10; do
    mkdir -p "$td/.m2herd/context/bulk$i/deep"
    printf -- '---\narea: bulk%s\nrelated: []\ndeep: ./deep/\nupdated: %s\n---\nbulk area %s body\n' "$i" "$(ts)" "$i" \
      > "$td/.m2herd/context/bulk$i/context.md"
  done
  step sync --dir "$td"
  resume_out="$("$self" resume --dir "$td")"
  printf '%s\n' "$resume_out" | grep -q 'more areas — m2herd status for all' || fail "resume: missing the area rollup line"
  [ "$(printf '%s\n' "$resume_out" | grep -c ' → .m2herd/context/')" -eq 8 ] || fail "resume: expected exactly 8 area rows under the cap"
  printf '%s\n' "$resume_out" | grep -q 'Recent factory lessons:' || fail "resume: lessons section lost under the cap"
  rlines="$(printf '%s\n' "$resume_out" | wc -l | tr -d ' ')"
  [ "$rlines" -le 45 ] || fail "resume report is $rlines lines (want <= ~40)"

  # ---- eval + loop: approved immutable eval, scored rounds, promote best patch --
  (
    cd "$td"
    git init -q
    git config user.email selftest@example.invalid
    git config user.name "m2herd selftest"
    printf 'base\n' > score.txt
    git add .gitignore score.txt
    git commit -qm "selftest base"
  )
  step eval draft --dir "$td" --slice loopdemo --cmd 'case "$(cat score.txt 2>/dev/null)" in good) jq -n "{score:0.9,passed:1,failed:0,hard_failed:false}" ;; bad) jq -n "{score:0.2,passed:0,failed:1,hard_failed:false}" ;; *) jq -n "{score:0.0,passed:0,failed:1,hard_failed:false}" ;; esac'
  step eval approve --dir "$td" --slice loopdemo
  grep -q '^approved:' <<<"$("$self" eval status --dir "$td" --slice loopdemo)" || fail "eval status missing approved eval"
  step loop run --dir "$td" --slice loopdemo --rounds 2 --attempt-cmd 'if [ "$M2HERD_LOOP_ROUND" = "1" ]; then printf "bad\n" > score.txt; else printf "good\n" > score.txt; fi'
  local loop_run_id loop_json
  loop_run_id="$(ls -1d "$td/.m2herd/loops"/l-* 2>/dev/null | sed 's#.*/##' | tail -1)"
  [ -n "$loop_run_id" ] || fail "loop run did not create .m2herd/loops/l-*"
  loop_json="$td/.m2herd/loops/$loop_run_id/run.json"
  jq -e '(.state=="scored") and (.best_round==2) and (.best_score==0.9)
         and (.rounds|length==2) and ([.rounds[] | select(.round==1) | .score][0] == 0.2)' \
    "$loop_json" >/dev/null || { cat "$loop_json" >&2; fail "loop run scoring assert"; }
  grep -q '^best: 2 score=0.9' <<<"$("$self" loop status --dir "$td" --run "$loop_run_id")" \
    || fail "loop status missing best-round summary"
  step loop promote --dir "$td" --run "$loop_run_id"
  [ "$(cat "$td/score.txt")" = "good" ] || fail "loop promote did not apply the best patch"
  jq -e '.state=="promoted"' "$loop_json" >/dev/null || fail "loop promote did not mark run promoted"

  # ---- dispatcher honesty: unknown subcommand FAILS -------------------------
  # `dispatch --all` shells out to `graph next`; a fallback that printed usage and
  # exited 0 was parsed by the caller as a ready-slice list. `help` still exits 0.
  local urc=0 uout
  uout="$("$self" definitely-not-a-subcommand --dir "$td" 2>&1 >/dev/null)" || urc=$?
  [ "$urc" -eq 2 ] || fail "unknown subcommand exited $urc (want 2)"
  printf '%s' "$uout" | grep -q 'unknown subcommand' || fail "unknown subcommand: no message on stderr"
  [ -z "$("$self" definitely-not-a-subcommand --dir "$td" 2>/dev/null)" ] \
    || fail "unknown subcommand wrote to stdout (must be stderr only, so callers cannot parse it)"
  "$self" help >/dev/null 2>&1 || fail "help must still exit 0"

  # ---- graph (v2.3 declared topology) ---------------------------------------
  # graph.json is written DIRECTLY here (fixtures): no m2herd command may mutate it.
  local gf="$td/.m2herd/graph.json" grc gout mrun mdir
  bad_graph() {   # bad_graph <label> <graph-json>: every error class must exit 2
    printf '%s\n' "$2" > "$gf"
    grc=0; "$self" graph lint --dir "$td" >/dev/null 2>&1 || grc=$?
    [ "$grc" -eq 2 ] || fail "graph lint($1) exited $grc (want 2)"
  }
  bad_graph malformed-json      '{nope'
  bad_graph missing-schema      '{"nodes":[],"edges":[]}'
  bad_graph duplicate-id        '{"schema_version":1,"nodes":[{"id":"a","kind":"slice"},{"id":"a","kind":"slice"}],"edges":[]}'
  bad_graph bad-id-token        '{"schema_version":1,"nodes":[{"id":"../escape","kind":"slice"}],"edges":[]}'
  bad_graph unknown-edge-target '{"schema_version":1,"nodes":[{"id":"a","kind":"slice"}],"edges":[{"from":"a","to":"ghost","type":"depends_on"}]}'
  bad_graph unknown-edge-type   '{"schema_version":1,"nodes":[{"id":"a","kind":"slice"},{"id":"b","kind":"slice"}],"edges":[{"from":"a","to":"b","type":"supersedes"}]}'
  bad_graph bad-kind            '{"schema_version":1,"nodes":[{"id":"a","kind":"worker"}],"edges":[]}'
  bad_graph undeclared-cycle    '{"schema_version":1,"nodes":[{"id":"a","kind":"slice"},{"id":"b","kind":"slice"}],"edges":[{"from":"a","to":"b","type":"depends_on","max_traversals":2},{"from":"b","to":"a","type":"depends_on"}]}'
  bad_graph owns-overlap        '{"schema_version":1,"nodes":[{"id":"a","kind":"slice","owns":["x.sh","y.sh"]},{"id":"b","kind":"slice","owns":["x.sh"]}],"edges":[]}'
  # graph next on an invalid graph: exit 2, nothing on stdout
  grc=0; gout="$("$self" graph next --dir "$td" 2>/dev/null)" || grc=$?
  [ "$grc" -eq 2 ] || fail "graph next on an invalid graph exited $grc (want 2)"
  [ -z "$gout" ] || fail "graph next printed '$gout' for an invalid graph (want nothing)"

  # a declared cycle is LEGAL (every edge carries max_traversals) — note, not error
  printf '%s\n' '{"schema_version":1,"nodes":[{"id":"a","kind":"slice"},{"id":"b","kind":"slice"}],"edges":[{"from":"a","to":"b","type":"depends_on","max_traversals":2},{"from":"b","to":"a","type":"depends_on","max_traversals":1}]}' > "$gf"
  grep -q '^note: declared cycle' <<<"$("$self" graph lint --dir "$td")" || fail "graph lint: declared cycle should be a note"
  "$self" graph lint --dir "$td" >/dev/null || fail "graph lint: declared cycle should exit 0"
  # overlapping owns WITH a depends_on path between the nodes is legal (serialized)
  printf '%s\n' '{"schema_version":1,"nodes":[{"id":"a","kind":"slice","owns":["x.sh"]},{"id":"b","kind":"slice","owns":["x.sh"]}],"edges":[{"from":"b","to":"a","type":"depends_on"}]}' > "$gf"
  "$self" graph lint --dir "$td" >/dev/null || fail "graph lint: overlapping owns with a depends_on path should exit 0"

  # a valid two-tier graph + fake workers[] state → lint clean, next/show correct
  cat > "$gf" <<'GRAPHEOF'
{"schema_version": 1, "updated_at": "1970-01-01T00:00:00Z",
 "nodes": [{"id": "engine",   "kind": "slice", "owns": ["scripts/m2herd.sh"]},
           {"id": "dispatch", "kind": "slice", "owns": ["scripts/m2herd-up.sh"]},
           {"id": "docs",     "kind": "slice", "owns": ["README.md"]},
           {"id": "tuiwork",  "kind": "slice", "owns": ["tui/"]},
           {"id": "gate1",    "kind": "gate",  "owns": []}],
 "edges": [{"from": "dispatch", "to": "engine", "type": "depends_on"},
           {"from": "docs",     "to": "engine", "type": "depends_on"},
           {"from": "gate1",    "to": "engine", "type": "depends_on"},
           {"from": "tuiwork",  "to": "docs",   "type": "depends_on"}]}
GRAPHEOF
  "$self" graph lint --dir "$td" >/dev/null || fail "graph lint: valid two-tier graph should exit 0"
  grep -qF 'edge: dispatch depends on engine (engine must finish first)' <<<"$("$self" graph lint --dir "$td")" \
    || fail "graph lint: missing the depends_on sentence form"
  grep -q '^note: node gate1 is kind gate' <<<"$("$self" graph lint --dir "$td")" \
    || fail "graph lint: gate node should be noted as never dispatched"
  jq '.workers=[{slice:"engine",state:"done",pane_id:"-",branch:"wip/m2herd-engine"},
                {slice:"tuiwork",state:"working",pane_id:"-",branch:"wip/m2herd-tuiwork"}]' \
    "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"
  # ready = kind slice, own state not working|spawned|done, all depends_on targets done;
  # topological order, nodes[] order for ties. engine(done)/tuiwork(working)/gate1(gate) are out.
  gout="$("$self" graph next --dir "$td")"
  [ "$gout" = "dispatch
docs" ] || fail "graph next(two-tier) printed '$gout' (want 'dispatch\\ndocs')"
  grep -q '^level 0$' <<<"$("$self" graph show --dir "$td")" || fail "graph show: missing topological levels"
  grep -q 'engine .*done' <<<"$("$self" graph show --dir "$td")" || fail "graph show: missing live state from workers[]"
  grep -q 'gate1 .*\[not dispatchable: gate\]' <<<"$("$self" graph show --dir "$td")" || fail "graph show: gate not marked"
  grep -q 'depends on -> engine' <<<"$("$self" graph show --dir "$td")" || fail "graph show: missing dependency line"
  # graph show is a pure renderer (same doctrine as dashboard)
  before="$(find "$td/.m2herd" -type f -exec cksum {} + | sort)"
  "$self" graph show --dir "$td" >/dev/null || fail "graph show exited non-zero"
  "$self" graph next --dir "$td" >/dev/null || fail "graph next exited non-zero"
  after="$(find "$td/.m2herd" -type f -exec cksum {} + | sort)"
  [ "$before" = "$after" ] || fail "graph show/next WROTE to .m2herd/ (both are read-only)"
  # absent graph.json: lint is a no-op note (§1), show/next are exit-2 errors naming the file
  mv "$gf" "$gf.away"
  grep -q '^note: no .m2herd/graph.json' <<<"$("$self" graph lint --dir "$td")" || fail "graph lint(absent): want a note"
  grc=0; "$self" graph show --dir "$td" >/dev/null 2>&1 || grc=$?
  [ "$grc" -eq 2 ] || fail "graph show(absent graph.json) exited $grc (want 2)"
  grc=0; gout="$("$self" graph next --dir "$td" 2>&1 >/dev/null)" || grc=$?
  [ "$grc" -eq 2 ] || fail "graph next(absent graph.json) exited $grc (want 2)"
  printf '%s\n' "$gout" | grep -q 'graph.json' || fail "graph next(absent graph.json) did not name the file on stderr"
  mv "$gf.away" "$gf"

  # ---- metrics.json over a synthetic run ------------------------------------
  # engine 00:00→00:10 (600s), dispatch 00:15→00:35 (1200s), orphan never collected.
  # wall = 00:35-00:00 = 2100; sum = 1800; efficiency = 0.857; dispatch idle gap = 300.
  mrun="r-20260101T000000Z"; mdir="$td/.m2herd/runs/$mrun"
  mkdir -p "$mdir/slices/engine" "$mdir/slices/dispatch" "$mdir/slices/orphan"
  jq -n --arg id "$mrun" '{run_id:$id, created_at:"2026-01-01T00:00:00Z", goal:"metrics fixture",
                           base:"main", slices:["engine","dispatch","orphan"]}' > "$mdir/run.json"
  mk_status() {  # mk_status <slice> <dispatched_at> <collected_at> <tokens> <cost>
    jq -n --arg s "$1" --arg d "$2" --arg c "$3" --argjson t "$4" --argjson u "$5" \
      '{slice:$s, state:"done", agent:"claude", runner:"pane", model:"", branch:("wip/m2herd-"+$s),
        worktree:"", dispatched_at:$d, collected_at:$c, tokens:$t, cost_usd:$u}' > "$mdir/slices/$1/status.json"
    printf 'synthetic report\n' > "$mdir/slices/$1/report.md"
  }
  mk_status engine   2026-01-01T00:00:00Z 2026-01-01T00:10:00Z 1000 0.5
  mk_status dispatch 2026-01-01T00:15:00Z 2026-01-01T00:35:00Z 2000 1.25
  mk_status orphan   2026-01-01T00:00:00Z ""                   0    0
  cat > "$gf" <<'GRAPHEOF'
{"schema_version": 1, "updated_at": "1970-01-01T00:00:00Z",
 "nodes": [{"id": "engine",   "kind": "slice", "owns": ["scripts/m2herd.sh"]},
           {"id": "dispatch", "kind": "slice", "owns": ["scripts/m2herd-up.sh"]},
           {"id": "orphan",   "kind": "slice", "owns": ["docs/orphan.md"]}],
 "edges": [{"from": "dispatch", "to": "engine", "type": "depends_on"}]}
GRAPHEOF
  step evolve analyze --dir "$td" --run "$mrun"
  [ -f "$mdir/metrics.json" ] || fail "evolve analyze did not write runs/$mrun/metrics.json"
  jq -e --arg id "$mrun" '
    (.run_id == $id) and (.computed_at | type == "string")
    and (.wall_clock_seconds == 2100) and (.worker_seconds_sum == 1800)
    and (.parallel_efficiency > 0.85) and (.parallel_efficiency < 0.86)
    and (.critical_path == ["engine","dispatch"]) and (.critical_path_seconds == 1800)
    and ([.slices[] | select(.slice=="engine")   | .seconds][0] == 600)
    and ([.slices[] | select(.slice=="dispatch") | .seconds][0] == 1200)
    and ([.slices[] | select(.slice=="dispatch") | .idle_gap_seconds][0] == 300)
    and ([.slices[] | select(.slice=="engine")   | .idle_gap_seconds][0] == null)
    and ([.slices[] | select(.slice=="orphan")   | .seconds][0] == null)
    and ([.slices[] | select(.slice=="dispatch") | .tokens][0] == 2000)
    and ([.slices[] | select(.slice=="dispatch") | .cost_usd][0] == 1.25)
  ' "$mdir/metrics.json" >/dev/null || { cat "$mdir/metrics.json" >&2; fail "metrics.json field assert"; }
  # unknown usage stays NULL, never 0: "no usage recorded" and "this slice was free"
  # are different claims. A pane worker whose transcript cannot be read must not be
  # reported as costing nothing.
  jq '.tokens=null | .cost_usd=null' "$mdir/slices/engine/status.json" > "$mdir/slices/engine/status.json.t" \
    && mv "$mdir/slices/engine/status.json.t" "$mdir/slices/engine/status.json"
  step evolve analyze --dir "$td" --run "$mrun"
  jq -e '([.slices[] | select(.slice=="engine") | .tokens][0] == null)
         and ([.slices[] | select(.slice=="engine") | .cost_usd][0] == null)
         and ([.slices[] | select(.slice=="engine") | .seconds][0] == 600)' \
    "$mdir/metrics.json" >/dev/null || { cat "$mdir/metrics.json" >&2; fail "metrics.json: unknown usage must be null, not 0"; }
  mk_status engine 2026-01-01T00:00:00Z 2026-01-01T00:10:00Z 1000 0.5
  step evolve analyze --dir "$td" --run "$mrun"
  # absent graph.json → still written, critical_path [], per-slice numbers intact
  mv "$gf" "$gf.away"
  step evolve analyze --dir "$td" --run "$mrun"
  jq -e '(.critical_path == []) and (.critical_path_seconds == 0) and (.wall_clock_seconds == 2100)
         and ([.slices[] | select(.slice=="engine") | .seconds][0] == 600)
         and ([.slices[] | select(.slice=="dispatch") | .idle_gap_seconds][0] == null)' \
    "$mdir/metrics.json" >/dev/null || fail "metrics.json without graph.json: want critical_path [] + per-slice numbers"
  mv "$gf.away" "$gf"
  jq '.workers=[]' "$ov" > "$ov.tmp" && mv "$ov.tmp" "$ov"

  echo "selftest: PASS"
}

# ---------- prompt: the prompt optimiser (delta vs intent) ---------------------
# Prompt improvement distilled from Felix Riesenberger (ex-Anthropic eng lead):
#   R1 verbs over adjectives — "you are an expert in X" only changes vocabulary,
#      "do what an experienced X would do" changes method (and forces a method list).
#   R2 absurd stretch target with the baseline and the ×N factor spelled out,
#      plus the "it is possible — try every way" clause.
#   R3 outcomes as invariants, not instances ("app is crash-free", not "fix crash #17").
#   R4 the agent never grades itself — every prompt needs an external verifier
#      command somebody else can run.
#   R5 one-sentence raw prompt -> FOUR explicit questions -> full rewrite.
#
# The distinction this encodes: a session sends two very different things.
#   followup information ("the file is at …", "the client wants v2") is CONTEXT —
#      filed verbatim, never reworded, never turned into an instruction.
#   a prompt with an intent ("make it faster") is an INSTRUCTION — decomposed,
#      put under the four questions, measured by the verifier.
# Getting that wrong is the classic failure both ways: a fact becomes a fake task,
# or a task gets buried in a context blob.
# shellcheck disable=SC2034  # the section names, kept as reference next to the classifier
PROMPT_SECTIONS="Objective|Context|Constraints|Intents|Done when|Verifier"
prompt_dir() { echo "$DIR/.m2herd/prompt"; }

# prompt_classify <text> -> echoes "kind<TAB>basis". Deterministic, no model.
prompt_classify() {
  local t="$1" lc
  lc="$(printf '%s' "$t" | tr '[:upper:]' '[:lower:]')"
  if printf '%s' "$lc" | grep -Eq '(^nein|^ne,|stattdessen|instead of|nicht .* sondern|revidiere|correction|korrektur|\bactually\b)'; then
    printf 'correction\tcontradiction marker\n'; return
  fi
  if printf '%s' "$lc" | grep -Eq '(darf nicht|must not|max(imal)? |mindestens|at least|only |nur |budget|deadline|frist|keine[nr]? )'; then
    printf 'constraint\tboundary wording\n'; return
  fi
  # followup: carries machine-checkable state and no imperative at the front
  if printf '%s' "$lc" | grep -Eq '([a-z0-9_./-]+\.(ts|tsx|js|jsx|py|go|rs|nix|sh|md|json|ya?ml|toml|sql))|(^|[^0-9])v?[0-9]+\.[0-9]+|(^| )(fyi|info|kontext|context|stand|aktuell|for the record|der kunde|die datei)'; then
    if ! printf '%s' "$lc" | grep -Eq '(^|: | - |—) *(bau|baue|mach|mache|add|addiere|füge|fuege|implement|implementiere|refactor|refaktoriere|fix|behebe|schreib|write|erstell|create|change|ändere|aendere|optimiere|optimize|reduziere|reduce|sorge|ensure|prüfe|check)'; then
      printf 'context\tcarries state, no imperative\n'; return
    fi
  fi
  printf 'intent\tinstructional\n'
}

prompt_mark_superseded() {  # mark the last Intents bullet as superseded
  local f="$1"
  awk '
    /^## Intents/ { insec = 1 }
    /^## / && !/^## Intents/ { if (insec) insec = 0 }
    { lines[NR] = $0; isin[NR] = insec }
    END {
      last = 0
      for (i = 1; i <= NR; i++) if (isin[i] && lines[i] ~ /^- \[ \]/) last = i
      for (i = 1; i <= NR; i++) if (i == last) print "~~" lines[i] "~~ (superseded)"; else print lines[i]
    }' "$f" > "$f.t" && mv "$f.t" "$f"
}

prompt_new() {
  resolve_dir; need_init
  [ -n "$TEXT" ] || { echo 'prompt new needs the raw one-sentence prompt' >&2; exit 2; }
  local pd f; pd="$(prompt_dir)"; mkdir -p "$pd"
  f="$pd/prompt.md"
  if [ -f "$f" ]; then mv "$f" "$pd/prompt-$(date -u +%Y%m%dT%H%M%SZ).md"; log "previous prompt archived"; fi
  cat > "$f" <<EOF
# Prompt

<!-- optimiser: answer the four questions, then rewrite in place. A prompt that
     still has an unanswered question or an empty Verifier is not done. -->

## Objective

$TEXT

## Context

## Constraints

## Intents

- [ ] $TEXT

## Done when

## Verifier

\`\`\`bash
# the command a THIRD party runs to grade this — never the agent's own opinion
\`\`\`

## Interview (answer all four, then rewrite)

1. What is the observable that says done? (turn it into an invariant, not an instance)
2. What would an experienced X do first, and in what order? (method, not role adjectives)
3. What is the stretch target, its baseline, and the ×N factor?
4. Which runnable command proves it, and what makes it fail?
EOF
  printf '%s\t%s\t%s\t%s\n' "$(ts)" new - "${TEXT:0:120}" >> "$pd/ledger.jsonl"
  log "prompt created → .m2herd/prompt/prompt.md (answer the interview, then rewrite)"
}

prompt_add() {
  resolve_dir; need_init
  [ -n "$TEXT" ] || { echo 'prompt add needs text' >&2; exit 2; }
  local pd f kind basis sec
  pd="$(prompt_dir)"; f="$pd/prompt.md"
  [ -f "$f" ] || { echo 'no prompt yet — run: m2herd prompt new "<raw>"' >&2; exit 2; }
  if [ -n "$PROMPT_AS" ]; then
    case "$PROMPT_AS" in context|intent|constraint|correction) kind="$PROMPT_AS"; basis="--as" ;;
      *) echo "unknown --as: $PROMPT_AS (context|intent|constraint|correction)" >&2; exit 2 ;; esac
  else
    IFS=$'\t' read -r kind basis <<<"$(prompt_classify "$TEXT")"
  fi
  # never file the same line twice
  if grep -Fqx -- "- [ ] $TEXT" "$f" || grep -Fqx -- "- $TEXT" "$f"; then
    log "already present — nothing added"; return
  fi
  case "$kind" in
    context)    sec="Context";    prompt_insert "$f" "$sec" "- $TEXT" ;;
    constraint) sec="Constraints";prompt_insert "$f" "$sec" "- $TEXT" ;;
    correction) sec="Intents"; prompt_mark_superseded "$f"; prompt_insert "$f" "$sec" "- [ ] CORRECTION: $TEXT" ;;
    *)          sec="Intents";    prompt_insert "$f" "$sec" "- [ ] $TEXT" ;;
  esac
  printf '%s\t%s\t%s\t%s\n' "$(ts)" add "$kind" "${TEXT:0:120}" >> "$pd/ledger.jsonl"
  log "filed as $kind ($basis) → ## $sec"
  [ "$kind" = "intent" ] && log "answer it under ## Interview and give it a Verifier"
  [ "$kind" = "intent" ] && return 0
  return 0
}

prompt_insert() {  # prompt_insert <file> <section> <line>  (appends at the END of the section)
  local f="$1" sec="$2" line="$3"
  awk -v sec="## $sec" -v line="$line" '
    $0 == sec { insec = 1; print; next }
    /^## / {
      if (insec) { print ""; print line; done = 1; insec = 0 }
      print; next
    }
    { print }
    END {
      if (insec) { print ""; print line; done = 1 }
      if (!done) { print "## " sec; print ""; print line }
    }' "$f" > "$f.t" && mv "$f.t" "$f"
}

prompt_audit() {
  resolve_dir
  local f findings=0
  f="$(prompt_dir)/prompt.md"
  [ -f "$f" ] || { echo "no prompt at $f" >&2; exit 2; }
  has() { grep -qiE "$1" "$f"; }
  # R4 — the one that matters most: no verifier, no prompt
  if ! awk '/^## Verifier/{v=1;next} /^## /{v=0} v && $0 !~ /^```/ && NF' "$f" | grep -qv '^#'; then
    echo "HIGH  no verifier command — the agent would grade itself (R4)"; findings=$((findings+1))
  fi
  has 'du bist ein|you are an? (experienced |senior )?(expert|entwickler|developer|engineer)' \
    && { echo "HIGH  role adjective without a method list — say what an experienced X DOES (R1)"; findings=$((findings+1)); }
  has 'unmöglich|unmoeglich|impossible|as fast as possible|so schnell wie möglich|so schnell wie moeglich' \
    && { echo "MED   no number — give a baseline and a ×N stretch target (R2)"; findings=$((findings+1)); }
  if grep -qE '^## Done when$' "$f" && ! awk '/^## Done when/{d=1;next} /^## /{d=0} d && NF' "$f" | grep -q .; then
    echo "HIGH  ## Done when empty — an instance is not an invariant (R3)"; findings=$((findings+1))
  fi
  awk '/^## Interview/{i=1;next} /^## /{i=0} i && /^[0-9]\./' "$f" | head -1 >/dev/null
  echo "---"
  if [ "$findings" -eq 0 ]; then echo "PASS ($findings findings)"; else echo "FAIL ($findings findings)"; exit 1; fi
}

prompt_cmd() {
  case "$PROMPT_ACTION" in
    new)   prompt_new ;;
    add)   prompt_add ;;
    classify) prompt_classify "$TEXT" ;;
    show)  resolve_dir; cat "$(prompt_dir)/prompt.md" ;;
    audit) prompt_audit ;;
    *) echo "usage: m2herd.sh prompt {new|add|show|audit} [--dir P] [--as context|intent|constraint|correction] \"text\"" >&2; exit 2 ;;
  esac
}

# ---------- dispatch ---------------------------------------------------------
case "$CMD" in
  boot)     boot ;;
  init)     init ;;
  status)   status_cmd ;;
  note)     note ;;
  refile)   refile ;;
  resume)   resume_cmd ;;
  sync)     sync_cmd ;;
  archive)  archive ;;
  gist)     gist_cmd ;;
  next)      next_cmd ;;
  graph)    graph_cmd ;;
  config)   config_cmd ;;
  doctor)   doctor_cmd ;;
  reap)     reap_cmd ;;
  evolve)
    case "$EVOLVE_ACTION" in
      analyze)   evolve_analyze ;;
      proposals) evolve_proposals ;;
      show)      evolve_show ;;
      apply)     evolve_apply ;;
      reject)    evolve_reject ;;
      *) echo "usage: m2herd.sh evolve {analyze|proposals|show|apply|reject} ..." >&2; exit 2 ;;
    esac
    ;;
  eval)     eval_cmd_group ;;
  prompt)   prompt_cmd ;;
  triage|gate) gate_cmd ;;
  loop)     loop_cmd_group ;;
  dashboard)
    # Tier-3 chain: --watch prefers the Go TUI (m2herd-tui, bubbletea) when installed —
    # correct Unicode widths + adaptive colors on any terminal. M2HERD_NO_TUI=1 forces
    # the bash fallback; the one-shot render (no --watch) always stays bash (hook/CI-safe).
    if [ "$WATCH" -eq 1 ] && [ "${M2HERD_NO_TUI:-}" != "1" ] && command -v m2herd-tui >/dev/null 2>&1; then
      exec m2herd-tui --dir "$DIR"
    elif [ "$WATCH" -eq 1 ]; then dashboard_watch; else dashboard; fi ;;
  room)
    # The machineroom viewer in THIS terminal: always the best available watcher
    # (Go TUI when installed, else the flicker-free bash watch). Same read-only
    # doctrine as dashboard. `m2herd-up room` runs this inside the herdr pane.
    if [ "${M2HERD_NO_TUI:-}" != "1" ] && command -v m2herd-tui >/dev/null 2>&1; then
      exec m2herd-tui --dir "$DIR"
    else dashboard_watch; fi ;;
  self-update) self_update_cmd ;;
  selftest)  selftest ;;
  help)      sed -n '2,/^$/p' "$0" ;;
  # An unknown subcommand must FAIL, not print usage and exit 0. `dispatch --all`
  # shells out to `graph next`; against a pre-v2.3 engine the old fallback returned
  # exit 0 plus 57 lines of this header, which the caller then parsed as a ready-slice
  # list. Every caller of every subcommand had the same hazard.
  *)         printf 'unknown subcommand: %s\n\n' "$CMD" >&2; sed -n '2,/^$/p' "$0" >&2; exit 2 ;;
esac
