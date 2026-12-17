#!/usr/bin/env bash
# herd-spawn <herd> <slice> [--resume] [--no-limits]   (docs/herd-flow-v2.md §4)
#
# Starts one herd worker ALWAYS in the tab "herd" of the anchor's workspace, never as a split in the
# orchestrator tab (that tab holds only the orchestrator and its herd-board). The tab is found by its label and
# created when missing; further workers split the TALLEST pane of the tab (down, or right once it has < 24
# rows — splitting under the last worker shrank panes to 0 rows, and 0-row panes cannot resume after a herdr
# restart). Focus goes back to the anchor afterwards.
#
# Reads from the herd dir:
#   <slice>.task.md   header `model:` (default claude-opus-5-5) and `effort:` (default high)
#   <slice>.repos     `repo branch base` per line; worktree = $HERD_WT_ROOT/<repo>/<slice>, the first one is the
#                     pane's cwd. A missing worktree is created by $HERD_SETUP or an executable <herd>/setup-wt.sh
#                     (called as `<cmd> <repo> <slice> <branch> <base>`), otherwise the start is refused.
#   <slice>.ctx.worker.md (from herd-context) or COMMON.md — the rules the prompt points at, when present.
# Refuses when herd-limits reports no free slot (prints why), or when the slice's last phase does not allow
# `working`. A new start runs `claude --session-id <uuid4> --model <m> --effort <e>`; --resume continues the
# session recorded in the last `working` event with `claude --resume <id>`, and when the last phase is
# `fix_queued` the prompt points at its befunde_file. A resumed worker whose pane is still alive and idle gets
# the prompt via `herdr agent prompt` in its own pane (never a second TUI on the same session).
# On success writes the `working` event via herd-phase (pane, session_id, model, effort, wt) and registers the
# herd dir with the anchor's herd-board (~/.cache/herd-board/<anchor>.herds).
#
# Exit: 0 started, 1 usage/input error, 3 no slot, 4 herdr failed, 5 started but the event write failed.
#
# Environment:
#   HERD_ANCHOR             orchestrator pane (default: HERD_ORCH_PANE, then HERDR_PANE_ID)
#   HERD_SPAWN_TAB          tab label (default: herd; an existing pre-3.0 `herde` tab is reused)
#   HERD_SPAWN_BY           `by` of the working event (default orchestrator; herd-watch sets watch)
#   HERD_WT_ROOT            worktree root (default ~/.herdr/worktrees)
#   HERD_SETUP              worktree setup command (see above)
#   HERD_GIT_NAME/HERD_GIT_EMAIL  exported as GIT_AUTHOR_* and GIT_COMMITTER_* in the worker shell
#   HERD_SPAWN_UNSET_KEYS=0 keep ANTHROPIC_API_KEY/ANTHROPIC_AUTH_TOKEN (default: unset — a stale key shadows a
#                           working claude.ai login and every worker dies with 401)
#   HERD_SPAWN_ENV          extra shell words run before claude
#   HERD_RESUME             note for a plain --resume (default: a restart note)
#   HERD_SPAWN_CONTEXT=0    do not regenerate <slice>.ctx.worker.md with herd-context before the start
#
# Codex workers (header `agent: codex`, default `agent: claude`): `model:` (default gpt-6.1-sol) must be listed in
# $HERD_CODEX_MODELS (default ~/.config/herd/codex-modelle.txt — the models the ChatGPT plan allows), `effort:`
# low|medium|high|xhigh (default medium) becomes -c model_reasoning_effort. Plan usage only, never API cost:
# the start refuses (exit 6) unless `codex login status` under forced_login_method="chatgpt" and without any
# OPENAI_* key reports ChatGPT; Codex itself runs under `env -u OPENAI_API_KEY …` with forced_login_method=
# "chatgpt" and check_for_update_on_startup=false — there is no fallback to the API or to another model.
# Sandbox: workspace-write (+ network) with --approve-for-me, writable: the worktrees, their git dirs, the herd
# dir, $HERD_CODEX_DIRS (space separated) and the header `codex_dirs:` (comma separated). The prompt (written to
# <herd>/<slice>.codex-prompt.md) carries the fixed rule block $HERD_CODEX_RULES (default
# ~/.config/herd/codex-regeln.md), since Codex does not read CLAUDE.md. HERD_REPORT_PANE overrides where the
# worker reports (default: the anchor; `-` = no report message). Mit HERD_ORCH_INBOX meldet nur herd-watch.
# The Codex session id is read from herdr
# (agent_session, reported by the herdr codex hook) or the newest rollout in ~/.codex/sessions for the worktree;
# --resume runs `codex resume <id>` (or `codex resume --last` in the worktree when no id was recorded).
#
# OpenAI limit: while the file $HERD_OPENAI_LIMIT (default ~/.config/herd/openai-limit) exists, a NEW start of an
# opencode/Codex slice runs as Claude Sonnet medium; when the slice's last event (fix_queued or queued) carries
# `neu_als=claude`, even --resume starts a NEW Claude Sonnet session in the same worktrees instead of resuming.
#
# opencode workers (header `agent: opencode`, interactive TUI): `model:` (default gpt-6.3-astra, provider openai)
# must be listed in $HERD_OPENCODE_MODELS (default ~/.config/herd/opencode-modelle.txt), `effort:` low|medium|high|
# xhigh (default medium) becomes the model variant. Plan usage only: the start refuses (exit 6) when any OPENAI_*
# variable is set or the `openai` entry of ~/.local/share/opencode/auth.json is not of type oauth (only that type
# field is read). opencode runs `--standalone --auto` (private server, permissions auto-approved — no sandbox like
# Codex's, the rule block is the only fence) under `env -u OPENAI_API_KEY …`; a pane shell that still has an
# OPENAI_* variable refuses. Model and variant go in via OPENCODE_CONFIG_CONTENT and a seeded model.json in the
# slice's own TUI state (XDG_STATE_HOME=$HERD_OPENCODE_STATE/<herd>/<slice>, default ~/.local/state/herd-opencode):
# the TUI has no -m, ignores the config variant and would take the variant and recent model of the shared state
# (measured 13.12.). OPENCODE_DISABLE_AUTOUPDATE=1. The prompt (<herd>/<slice>.opencode-prompt.md) carries the rule
# block $HERD_OPENCODE_RULES (default: the Codex block ~/.config/herd/codex-regeln.md). The session id comes from
# herdr (agent_session) or the newest `opencode session list` entry for the worktree; --resume runs
# `opencode --session <id>` (or `--continue` in the worktree when none was recorded). HERD_REPORT_PANE and
# HERD_CODEX_SID_WAIT apply as for Codex.
#
# Restack: when the slice's last event is `fix_queued` with `restack: true` (the merge train found a conflict with
# main), even --resume starts a NEW opencode session ($HERD_RESTACK_MODEL, default gpt-6.3-astra, effort medium, under
# the opencode rules above) in the same worktrees that merges main into the branch. The worker's own session stays for
# later rounds: a resume continues the newest working event of the slice's own agent. While the OpenAI limit file
# exists, a restack resumes the worker instead.
set -euo pipefail

here=$(dirname "$(realpath "$0")")
usage() { sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; }
die() { echo "herd-spawn: $1" >&2; exit "${2:-1}"; }

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  --selftest) exec python3 "$here/../tests/spawnwatch/test_spawnwatch.py" -k Spawn ;;
esac

herd=${1:-}; slice=${2:-}
[ -n "$herd" ] && [ -n "$slice" ] || { usage >&2; exit 1; }
shift 2
resume=0; check_limits=1
for a in "$@"; do
  case $a in
    --resume) resume=1 ;;
    --no-limits) check_limits=0 ;;
    *) die "unknown argument $a" ;;
  esac
done
[ -d "$herd" ] || die "herd dir $herd missing"
herd=$(cd "$herd" && pwd)   # panes and the board need absolute paths
anchor=${HERD_ANCHOR:-${HERD_ORCH_PANE:-${HERDR_PANE_ID:-}}}
[ -n "$anchor" ] || die "no anchor pane: run from inside a herdr pane or set HERD_ANCHOR"
ws=${anchor%%:*}
label=${HERD_SPAWN_TAB:-herd}
legacy=""; [ -n "${HERD_SPAWN_TAB:-}" ] || legacy=herde   # `herde` is the pre-3.0 label
[ -f "$herd/$slice.task.md" ] || die "$slice.task.md missing in $herd"

# --- the slice as declared + its event history (via herd_events, never parsed twice) ---------------------------
meta=$(python3 - "$here" "$herd" "$slice" "$resume" <<'PY'
import json, os, sys
sys.path.insert(0, sys.argv[1])
import herd_events as he
herd, s, resume = sys.argv[2], sys.argv[3], sys.argv[4] == "1"
hdr = he.task_header(herd, s)
agent = (hdr.get("agent") or "claude").strip().lower()
st = he.state(herd)
cur = st.get(s)
# 15.12.: `neu_als=claude` am letzten Ereignis (fix_queued/queued, geschrieben von einer Limit-Prüfung der Herde, wenn
# ein opencode/Codex-Worker am OpenAI-Limit hängt): statt die Sitzung fortzusetzen, eine NEUE Claude-Sitzung (Sonnet
# medium) im selben Worktree starten. Zweig, Worktree und PR bleiben; die alte Pane hat der Aufrufer geschlossen.
neu = bool(cur) and cur["phase"] in ("fix_queued", "queued") and str(cur.get("neu_als") or "").lower() == "claude"
if neu:
    resume = False
    agent, hdr = "claude", {**hdr, "model": "claude-sonnet-5-5", "effort": "medium"}
# 15.12. (Satie): ist das Wochenlimit des OpenAI-Plans erreicht, starten neue opencode/Codex-Slices als Claude Sonnet.
# Schalter: Datei $HERD_OPENAI_LIMIT (Standard ~/.config/herd/openai-limit) existiert. Fortsetzungen bleiben beim Agenten,
# der die Sitzung hat (eine opencode-Sitzung lässt sich nicht in Claude fortsetzen).
limit_flag = os.environ.get("HERD_OPENAI_LIMIT") or os.path.expanduser("~/.config/herd/openai-limit")
# 16.12.: Konflikt mit main (Merge-Zug, fix_queued mit restack) ist mechanisch: astra bringt den Zweig auf main, in einer
# neuen Sitzung im selben Worktree. Am OpenAI-Limit setzt stattdessen der Worker selbst fort.
restack = bool(cur) and cur["phase"] == "fix_queued" and cur.get("restack") is True and not neu \
    and not os.path.exists(limit_flag)
if restack:
    resume = False
    agent = "opencode"
    hdr = {**hdr, "model": os.environ.get("HERD_RESTACK_MODEL") or "gpt-6.3-astra", "effort": "medium"}
if agent in ("codex", "opencode") and not resume and not restack and os.path.exists(limit_flag):
    agent, hdr = "claude", {**hdr, "model": "claude-sonnet-5-5", "effort": "medium"}
if agent == "codex":
    out = {"agent": agent, "model": hdr.get("model") or "gpt-6.1-sol", "effort": hdr.get("effort") or "medium",
           "codex_dirs": [d.strip() for d in (hdr.get("codex_dirs") or "").split(",") if d.strip()]}
elif agent == "opencode":
    out = {"agent": agent, "model": hdr.get("model") or "gpt-6.3-astra", "effort": hdr.get("effort") or "medium"}
else:
    out = {"agent": agent, "model": hdr.get("model") or "claude-opus-5-5", "effort": hdr.get("effort") or "high"}
try:
    out["repos"] = he.repos(herd, s)
except ValueError as e:
    out["error"] = str(e)
out["neu"] = neu
out["restack"] = restack
out["phase"] = cur["phase"] if cur else ""
out["allowed"] = "working" in he.TRANSITIONS.get(cur["phase"] if cur else None, set())
out["befunde_file"] = cur.get("befunde_file", "") if cur else ""
# the newest working event of this agent carries the session to continue and the pane it last ran in (a restack or
# neu_als session of another agent in between is not the worker's session)
last_work = None
for ev in he.read(herd):
    if ev["slice"] == s and ev["phase"] == "working" and (ev.get("agent") or "claude") == agent:
        last_work = ev
out["session_id"] = (last_work or {}).get("session_id", "")
out["last_pane"] = (last_work or {}).get("pane", "")
print(json.dumps(out))
PY
)
err=$(jq -r '.error // empty' <<<"$meta")
[ -z "$err" ] || die "$err"
model=$(jq -r .model <<<"$meta"); effort=$(jq -r .effort <<<"$meta")
phase=$(jq -r .phase <<<"$meta"); befunde=$(jq -r .befunde_file <<<"$meta")
sid_old=$(jq -r .session_id <<<"$meta"); last_pane=$(jq -r .last_pane <<<"$meta")
agent=$(jq -r .agent <<<"$meta")
neu=$(jq -r '.neu // false' <<<"$meta")
[ "$neu" = true ] && resume=0   # neu_als=claude: new Claude session in the same worktree, never a resume
restack=$(jq -r '.restack // false' <<<"$meta")
[ "$restack" = true ] && resume=0   # restack: new opencode session in the same worktree
model_re='^[][A-Za-z0-9._:@-]+$'   # e.g. claude-opus-5-5, claude-opus-5-5[1m]
[[ $model =~ $model_re ]] || die "bad model '$model' in $slice.task.md"
case $agent in
  claude)
    case $effort in low|medium|high|xhigh|max) ;; *) die "bad effort '$effort' in $slice.task.md (low|medium|high|xhigh|max)" ;; esac ;;
  codex)
    case $effort in low|medium|high|xhigh) ;; *) die "bad effort '$effort' in $slice.task.md (codex: low|medium|high|xhigh)" ;; esac
    models_file=${HERD_CODEX_MODELS:-$HOME/.config/herd/codex-modelle.txt}
    [ -f "$models_file" ] || die "codex: $models_file missing — no list of plan models, no start"
    grep -v '^\s*#' "$models_file" | awk '{print $1}' | grep -qxF "$model" || \
      die "codex: model '$model' is not in the ChatGPT plan list $models_file — no start, no fallback to the API or another model"
    codex_rules=${HERD_CODEX_RULES:-$HOME/.config/herd/codex-regeln.md}
    [ -f "$codex_rules" ] || die "codex: rule block $codex_rules missing — no start"
    command -v codex >/dev/null 2>&1 || die "codex: codex not on PATH"
    ;;
  opencode)
    case $effort in low|medium|high|xhigh) ;; *) die "bad effort '$effort' in $slice.task.md (opencode: low|medium|high|xhigh)" ;; esac
    models_file=${HERD_OPENCODE_MODELS:-$HOME/.config/herd/opencode-modelle.txt}
    [ -f "$models_file" ] || die "opencode: $models_file missing — no list of plan models, no start"
    grep -v '^\s*#' "$models_file" | awk '{print $1}' | grep -qxF "$model" || \
      die "opencode: model '$model' is not in the ChatGPT plan list $models_file — no start, no fallback to the API or another model"
    codex_rules=${HERD_OPENCODE_RULES:-$HOME/.config/herd/codex-regeln.md}
    [ -f "$codex_rules" ] || die "opencode: rule block $codex_rules missing — no start"
    command -v opencode >/dev/null 2>&1 || die "opencode: opencode not on PATH"
    ;;
  *) die "bad agent '$agent' in $slice.task.md (claude|codex|opencode)" ;;
esac
# every OPENAI_* variable that could route Codex to the paid API; unset in the check, the shell and the command
codex_unset=(OPENAI_API_KEY OPENAI_BASE_URL OPENAI_ORG_ID OPENAI_ORGANIZATION OPENAI_PROJECT_ID CODEX_API_KEY)
codex_env() { local a=(env); local v; for v in "${codex_unset[@]}"; do a+=(-u "$v"); done; "${a[@]}" "$@"; }
[ "$(jq -r .allowed <<<"$meta")" = true ] || die "$slice is ${phase:-?} — ${phase:-nothing} -> working is not allowed"
[ "$(jq '.repos | length' <<<"$meta")" -gt 0 ] || die "$slice.repos missing or empty (one line per repo: repo branch base)"
if [ "$resume" = 1 ] && [ -z "$sid_old" ] && [ "$agent" = claude ]; then
  die "--resume: no session_id recorded for $slice — start it without --resume"
fi

# --- worktrees -------------------------------------------------------------------------------------------------
wt_root=${HERD_WT_ROOT:-$HOME/.herdr/worktrees}
setup=${HERD_SETUP:-}
[ -z "$setup" ] && [ -x "$herd/setup-wt.sh" ] && setup="$herd/setup-wt.sh"
wts=()
while IFS=$'\t' read -r repo branch base; do
  wt="$wt_root/$repo/$slice"
  if [ ! -d "$wt" ]; then
    [ -n "$setup" ] || die "worktree $wt missing (set HERD_SETUP or add $herd/setup-wt.sh)"
    # shellcheck disable=SC2086  # HERD_SETUP may carry its own arguments
    $setup "$repo" "$slice" "$branch" "$base" >&2 || die "setup $repo/$slice failed ($setup)"
    [ -d "$wt" ] || die "setup ran but $wt is still missing"
  fi
  wts+=("$(cd "$wt" && pwd)")
done < <(jq -r '.repos[] | [.repo, .branch, .base] | @tsv' <<<"$meta")
first=${wts[0]}
wt_json=$(printf '%s\n' "${wts[@]}" | jq -R . | jq -sc .)

# --- budget ----------------------------------------------------------------------------------------------------
if [ "$check_limits" = 1 ]; then
  lim_rc=0
  lim=$("$here/herd-limits" "$herd" --anchor "$anchor" 2>&1) || lim_rc=$?
  [ "$lim_rc" = 0 ] || die "no slot for $slice: $lim" 3
fi

# --- prompt + command ------------------------------------------------------------------------------------------
name=$(basename "$herd")
task="$herd/$slice.task.md"
rules=""
# a herd that uses herd-context (ctx.env or an earlier ctx file) gets it regenerated on every start, so a fix
# round started by herd-watch carries the befunde file and current heads; a failure only warns
if [ "${HERD_SPAWN_CONTEXT:-1}" != 0 ] && [ -x "$here/herd-context" ] && \
   { [ -f "$herd/ctx.env" ] || [ -f "$herd/$slice.ctx.worker.md" ]; }; then
  "$here/herd-context" worker "$herd" "$slice" >/dev/null 2>&1 || echo "herd-spawn: herd-context worker $slice failed — using the old context file" >&2
fi
if [ -f "$herd/$slice.ctx.worker.md" ]; then rules="$herd/$slice.ctx.worker.md"
elif [ -f "$herd/COMMON.md" ]; then rules="$herd/COMMON.md"; fi
if [ "$resume" = 1 ]; then
  sid=$sid_old
  if [ "$phase" = fix_queued ]; then
    [ -n "$befunde" ] || die "$slice is fix_queued but the event has no befunde_file"
    case $befunde in /*) ;; *) befunde="$herd/$befunde" ;; esac
    prompt="Orchestrator: the review found problems in your slice $slice. Read $befunde, fix every medium and high finding in your worktrees ($(IFS=' '; echo "${wts[*]}")), re-run the touched tests, push, update $herd/$slice.status.json and report again as the first time."
  else
    prompt=${HERD_RESUME:-"Orchestrator: your session was resumed after an interruption; background jobs are gone. Check your worktrees (git status, git log), rewrite $herd/$slice.status.json and continue your task $task."}
  fi
else
  sid=$(python3 -c 'import uuid; print(uuid.uuid4())')
  prompt="You are worker $slice of herd $name."
  [ -n "$rules" ] && prompt="$prompt Read $rules first, then your task $task, and work through it." \
                  || prompt="$prompt Read your task $task and work through it."
  if [ "$restack" = true ]; then
    [ -n "$befunde" ] && case $befunde in /*) ;; *) befunde="$herd/$befunde" ;; esac
    prompt="You are worker $slice of herd $name, started only for a restack: the merge train found that the branch conflicts with main${befunde:+ (details: $befunde)}. The task $task is already built and reviewed — do not redo or extend it. In your worktrees ($(IFS=' '; echo "${wts[*]}")): git fetch origin main, merge origin/main into your branch (no rebase, no force push), resolve the conflicts so that both sides keep working, run the tests of the files you touched, push, then add a section 'Restack' to $herd/$slice.out.md (conflicting files, how resolved, test counts) and report as the rules say. Change nothing else."
  elif [ "$neu" = true ]; then
    [ -n "$befunde" ] && case $befunde in /*) ;; *) befunde="$herd/$befunde" ;; esac
    prompt="$prompt Another agent worked on this slice before you and stopped at its usage limit: continue from the state in your worktrees ($(IFS=' '; echo "${wts[*]}")) — keep its commits, branch and PR.${befunde:+ Read $befunde first.}"
  elif [ "$phase" = fix_queued ] && [ -n "$befunde" ]; then
    case $befunde in /*) ;; *) befunde="$herd/$befunde" ;; esac
    prompt="$prompt This is a fix round: the review findings are in $befunde."
  fi
fi

pre="cd $(printf '%q' "$first"); export HERD_DIR=$(printf '%q' "$herd") HERD_SLICE=$(printf '%q' "$slice"); "
[ "${HERD_SPAWN_UNSET_KEYS:-1}" = 0 ] || pre="${pre}unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN; "
if [ -n "${HERD_GIT_NAME:-}" ]; then
  q=$(printf '%q' "$HERD_GIT_NAME"); pre="${pre}export GIT_AUTHOR_NAME=$q GIT_COMMITTER_NAME=$q; "
fi
if [ -n "${HERD_GIT_EMAIL:-}" ]; then
  q=$(printf '%q' "$HERD_GIT_EMAIL"); pre="${pre}export GIT_AUTHOR_EMAIL=$q GIT_COMMITTER_EMAIL=$q; "
fi
[ -n "${HERD_SPAWN_ENV:-}" ] && pre="$pre$HERD_SPAWN_ENV; "
if [ "$agent" = codex ]; then
  # plan usage only: the login must be the ChatGPT one, checked without any OPENAI_* key in the environment
  login=$(codex_env codex -c 'forced_login_method="chatgpt"' login status 2>&1 || true)
  grep -q 'ChatGPT' <<<"$login" || \
    die "codex: login status is not ChatGPT ('$(head -1 <<<"$login")') — no start, no fallback to the API; log in with 'codex login' (ChatGPT)" 6
elif [ "$agent" = opencode ]; then
  # plan usage only: no OPENAI_* in sight and the openai login is the ChatGPT OAuth one (only its type is read)
  oc_vars=$(compgen -e | grep '^OPENAI_' | tr '\n' ' ' || true)
  [ -z "$oc_vars" ] || \
    die "opencode: OPENAI_* is set (${oc_vars% }) — no start, no fallback to the API; unset it and start again" 6
  oc_auth=${XDG_DATA_HOME:-$HOME/.local/share}/opencode/auth.json
  oc_type=$(python3 -c 'import json,sys
try:
    e = json.load(open(sys.argv[1], encoding="utf-8")).get("openai")
    print(e.get("type", "") if isinstance(e, dict) else "")
except Exception:
    print("")' "$oc_auth")
  [ "$oc_type" = oauth ] || \
    die "opencode: the openai login in $oc_auth is '${oc_type:-missing}', not oauth (ChatGPT plan) — no start, no fallback to the API; log in with 'opencode auth' (ChatGPT)" 6
fi
if [ "$agent" = codex ] || [ "$agent" = opencode ]; then
  report=${HERD_REPORT_PANE:-$anchor}
  if [ "$report" = - ]; then
    meldung="Keine Meldung (Probelauf) — der Bericht genügt."
  elif [ -n "${HERD_ORCH_INBOX:-}" ]; then
    meldung="Keine Pane-Meldung, auch bei Blockade. \`$slice.out.md\` und \`$slice.status.json\` genügen; herd-watch meldet dem Orchestrator. Als letzte Ausgabe \`TASK_DONE_$slice\`."
  else
    meldung="\`herdr agent prompt $report \"HERD $slice: done <PR-Link(s)>\"\` (bzw. \`HERD $slice: blocked: <Grund>\`), genau eine Zeile, nur an diese Pane. Danach als letzte Ausgabe \`TASK_DONE_$slice\`."
  fi
  # Fortgesetzte Sitzungen erhalten nur den Kurzprompt und kennen eventuell noch den alten Meldeweg.
  if [ "$resume" = 1 ] && [ -n "${HERD_ORCH_INBOX:-}" ]; then
    prompt="$prompt Für die Abgabe gilt jetzt: $meldung"
  fi
  # the rule block goes into the prompt itself: Codex and opencode do not read CLAUDE.md and must not skip it
  pfile="$herd/$slice.$agent-prompt.md"
  {
    printf '%s\n\n' "$prompt"
    [ "$agent" = codex ] || printf '%s\n\n' "Du läufst als opencode-Worker ($model über den ChatGPT-Plan). Die folgenden Regeln gelten für dich wörtlich; wo sie Codex nennen, bist du gemeint, und ~/.local/share/opencode/auth.json zählt wie ~/.codex/auth.json. Es gibt keine Sandbox: was die Regeln verbieten, tust du nicht, auch wenn es technisch ginge."
    SLICE=$slice HERD=$herd WTS="$(IFS=' '; echo "${wts[*]}")" MODEL=$model MELDUNG=$meldung \
      python3 -c 'import os,sys
t = open(sys.argv[1], encoding="utf-8").read()
for k, v in (("SLICE", "SLICE"), ("HERD", "HERD"), ("WORKTREES", "WTS"), ("MODEL", "MODEL"), ("MELDUNG", "MELDUNG")):
    t = t.replace("{{%s}}" % k, os.environ[v])
sys.stdout.write(t)' "$codex_rules"
  } > "$pfile.tmp" && mv "$pfile.tmp" "$pfile"
fi
if [ "$agent" = opencode ]; then
  # model + variant via config (the TUI has no -m); --standalone: a private server in this environment, not the
  # shared background service; the guard refuses when the pane shell still carries an OPENAI_* variable
  oc_cfg=$(jq -cn --arg m "openai/$model" --arg v "$effort" '{model: $m, agent: {build: {model: $m, variant: $v}}}')
  upre="unset ${codex_unset[*]}; "
  envu=$(printf -- '-u %s ' "${codex_unset[@]}")
  # own TUI state per slice: the shared ~/.local/state/opencode/model.json keeps a variant per model (and recent
  # models) that beats the config — measured 13.12.: effort low ran as the stored `high`, with empty state as `default`
  oc_state=${HERD_OPENCODE_STATE:-$HOME/.local/state/herd-opencode}/$(basename "$herd")/$slice
  # the TUI ignores agent.build.variant and takes the variant from its state: seed it (the dir is this slice's own)
  mkdir -p "$oc_state/opencode"
  jq -n --arg m "$model" --arg v "$effort" \
    '{recent: [{providerID: "openai", modelID: $m}], favorite: [], variant: {("openai/" + $m): $v}}' \
    > "$oc_state/opencode/model.json"
  oc_env="OPENCODE_CONFIG_CONTENT=$(printf '%q' "$oc_cfg") OPENCODE_DISABLE_AUTOUPDATE=1 XDG_STATE_HOME=$(printf '%q' "$oc_state")"
  if [ "$resume" = 1 ]; then
    rpfile="$herd/$slice.opencode-resume.md"
    printf '%s\n' "$prompt" > "$rpfile"
    if [ -n "$sid_old" ]; then target="--session $(printf '%q' "$sid_old")"; else target=--continue; fi
    oc_args="--standalone --auto $target --prompt \"\$(cat $(printf '%q' "$rpfile"))\""
  else
    oc_args="--standalone --auto --prompt \"\$(cat $(printf '%q' "$pfile"))\""
  fi
  cmd="${pre}${upre}if env | grep -q '^OPENAI_'; then echo 'herd-spawn error: OPENAI_* still set in this shell — opencode not started'; else env ${envu}${oc_env} opencode $oc_args; fi"
elif [ "$agent" = codex ]; then
  # writable roots: worktrees (cwd + --add-dir), their per-worktree git dirs and the shared objects/refs/logs
  # (Codex keeps every `.git` read-only otherwise, so no commit would work), the herd dir, extra dirs
  cflags=(-m "$model" -c "model_reasoning_effort=\"$effort\"" -c 'forced_login_method="chatgpt"'
          -c 'check_for_update_on_startup=false' -c 'sandbox_workspace_write.network_access=true'
          --approve-for-me -C "$first" --add-dir "$herd")   # --approve-for-me = workspace-write + automatic review
  for wt in "${wts[@]}"; do
    cflags+=(-c "projects.\"$wt\".trust_level=\"trusted\"")
    [ "$wt" = "$first" ] || cflags+=(--add-dir "$wt")
    gd=$(git -C "$wt" rev-parse --absolute-git-dir 2>/dev/null || true)
    cd_=$(cd "$wt" && cd "$(git rev-parse --git-common-dir 2>/dev/null || echo .)" && pwd)
    for d in "$gd" "$cd_/objects" "$cd_/refs" "$cd_/logs"; do [ -n "$d" ] && [ -d "$d" ] && cflags+=(--add-dir "$d"); done
  done
  # shellcheck disable=SC2206,SC2207  # space separated on purpose
  extra=(${HERD_CODEX_DIRS:-} $(jq -r '.codex_dirs[]?' <<<"$meta"))
  for d in "${extra[@]}"; do d=${d/#\~/$HOME}; [ -d "$d" ] && cflags+=(--add-dir "$d"); done
  qflags=$(printf '%q ' "${cflags[@]}")
  upre="unset ${codex_unset[*]}; "
  envu=$(printf -- '-u %s ' "${codex_unset[@]}")
  if [ "$resume" = 1 ]; then
    rpfile="$herd/$slice.codex-resume.md"
    printf '%s\n' "$prompt" > "$rpfile"
    if [ -n "$sid_old" ]; then target=$sid_old; else target=--last; fi
    cmd="${pre}${upre}env ${envu}codex resume $qflags$(printf '%q' "$target") \"\$(cat $(printf '%q' "$rpfile"))\""
  else
    cmd="${pre}${upre}env ${envu}codex $qflags\"\$(cat $(printf '%q' "$pfile"))\""
  fi
# --permission-mode auto, not --dangerously-skip-permissions: an orchestrator in auto mode gets the latter
# blocked as unsafe agent creation. The prompt is argv, so no separate `agent prompt` can race the TUI.
elif [ "$resume" = 1 ]; then
  cmd="${pre}claude --resume $sid --model $(printf '%q' "$model") --effort $effort --permission-mode auto $(printf '%q' "$prompt")"
else
  cmd="${pre}claude --session-id $sid --model $(printf '%q' "$model") --effort $effort --permission-mode auto $(printf '%q' "$prompt")"
fi

hj() { herdr "$@" || die "herdr $* failed" 4; }

# --- a resumed worker whose pane is still alive: talk to it there ----------------------------------------------
pane=""; mode=new
if [ "$resume" = 1 ] && [ -n "$last_pane" ]; then
  agents=$(hj agent list)
  a_status=$(jq -r --arg p "$last_pane" '.result.agents[] | select(.pane_id==$p) | .agent_status' <<<"$agents" | head -1)
  a_sess=$(jq -r --arg p "$last_pane" '.result.agents[] | select(.pane_id==$p) | (.agent_session.value // "")' <<<"$agents" | head -1)
  if [ -n "$a_status" ] && { [ -z "$a_sess" ] || [ "$a_sess" = "$sid" ]; }; then
    case $a_status in
      working|blocked) die "$slice is still $a_status in $last_pane — nothing to resume" ;;
      *) pane=$last_pane; mode=prompt ;;
    esac
  elif [ -z "$a_status" ] && hj pane list | jq -e --arg p "$last_pane" '.result.panes[] | select(.pane_id==$p)' >/dev/null; then
    pane=$last_pane; mode=run   # bare shell left after the TUI died: resume in place
  fi
fi

# --- otherwise place a new pane in the herd tab -----------------------------------------------------------------
created=0
if [ -z "$pane" ]; then
  tab=$(hj tab list | jq -r --arg ws "$ws" --arg l "$label" --arg o "$legacy" \
    '[.result.tabs[] | select(.workspace_id==$ws and (.label==$l or ($o != "" and .label==$o)))] | sort_by(.label != $l) | .[0].tab_id // empty')
  big=""; rows=0
  if [ -n "$tab" ]; then
    read -r big rows < <(hj pane list | jq -r --arg t "$tab" '[.result.panes[] | select(.tab_id==$t)] | max_by(.scroll.viewport_rows // 0) | if . then "\(.pane_id) \(.scroll.viewport_rows // 0)" else "" end') || true
  fi
  if [ -z "$big" ]; then   # no herd tab (or an empty one about to close)
    # first worker: open a pane next to the anchor, then move it straight into a new tab
    pane=$(hj pane split --pane "$anchor" --direction right --cwd "$first" --no-focus | jq -r '.result.pane.pane_id')
    tab=$(hj pane move "$pane" --new-tab | jq -r '.result.move_result.created_tab.tab_id')
    hj tab rename "$tab" "$label" >/dev/null
  else
    dir=down; [ "${rows:-0}" -ge 24 ] || dir=right
    pane=$(hj pane split --pane "$big" --direction "$dir" --cwd "$first" --no-focus | jq -r '.result.pane.pane_id')
  fi
  [ -n "$pane" ] && [ "$pane" != null ] || die "herdr returned no pane id" 4
  created=1
  # a pane move steals focus — hand it back to the orchestrator
  herdr agent focus "$anchor" >/dev/null 2>&1 || herdr tab focus "${anchor%:*}:t1" >/dev/null 2>&1 || true
fi

if [ "$mode" = prompt ]; then
  herdr agent prompt "$pane" "$prompt" >/dev/null || die "herdr agent prompt $pane failed" 4
elif ! herdr pane run "$pane" "$cmd" >/dev/null; then
  [ "$created" = 1 ] && herdr pane close "$pane" >/dev/null 2>&1 || true
  die "herdr pane run $pane failed" 4
fi

note="started"; [ "$resume" = 1 ] && note="resumed session ($mode)"
[ "$phase" = fix_queued ] && note="$note, fix round"
[ "$neu" = true ] && note="$note, new Claude session after OpenAI limit (neu_als=claude)"
[ "$restack" = true ] && note="$note, restack: new $agent session ($model)"
if [ "$agent" != claude ] && [ "$mode" != prompt ]; then
  # Codex and opencode pick their own session id: herdr learns it from their herdr hook/plugin; for Codex else the
  # newest rollout file in ~/.codex/sessions whose session_meta names this worktree and that started after this call
  t0=$(date +%s); wait_s=${HERD_CODEX_SID_WAIT:-90}; found=""; seen=0
  while [ $(( $(date +%s) - t0 )) -lt "$wait_s" ]; do
    alist=$(herdr agent list 2>/dev/null || true)
    jq -e --arg p "$pane" --arg a "$agent" '.result.agents[] | select(.pane_id==$p and .agent==$a)' <<<"$alist" >/dev/null 2>&1 && seen=1
    if [ "$seen" = 0 ]; then   # herdr may name it late: an agent process in the worktree counts too
      for p in /proc/[0-9]*; do
        [ "$(readlink "$p/cwd" 2>/dev/null)" = "$first" ] && grep -q "$agent" "$p/comm" 2>/dev/null && { seen=1; break; }
      done
    fi
    found=$(jq -r --arg p "$pane" --arg a "$agent" \
      '.result.agents[] | select(.pane_id==$p and .agent==$a) | (.agent_session.value // empty)' <<<"$alist" | head -1) || true
    if [ -z "$found" ] && [ "$agent" = opencode ] && [ "$seen" = 1 ]; then
      # the herdr opencode plugin does not report a session id: ask opencode for the newest session in the worktree
      found=$( (cd "$first" && codex_env OPENCODE_DISABLE_AUTOUPDATE=1 timeout 30 opencode session list --standalone \
        --format json -n 5 2>/dev/null) | jq -r --arg d "$first" --argjson t "$(( (t0 - 5) * 1000 ))" \
        '[.[]? | select(.directory==$d and .created>=$t)] | max_by(.created) | .id // empty' 2>/dev/null) || true
    fi
    if [ -z "$found" ] && [ "$agent" = codex ]; then
      found=$(python3 - "$first" "$t0" <<'PY'
import glob, json, os, sys
cwd, t0 = sys.argv[1], float(sys.argv[2]) - 5
best = None
for f in glob.glob(os.path.expanduser("~/.codex/sessions/*/*/*/rollout-*.jsonl")):
    try:
        if os.path.getmtime(f) < t0:
            continue
        with open(f, encoding="utf-8") as h:
            meta = json.loads(h.readline()).get("payload") or {}
    except (OSError, ValueError):
        continue
    if meta.get("cwd") == cwd and meta.get("id"):
        if best is None or os.path.getctime(f) > best[0]:
            best = (os.path.getctime(f), meta["id"])
print(best[1] if best else "")
PY
)
    fi
    [ -n "$found" ] && break
    sleep 3
  done
  if [ "$seen" = 0 ] && [ -z "$found" ]; then
    # the agent exited at once (bad flag, rejected model, no login): nothing runs, so no working event either
    why=$(herdr pane read "$pane" --source recent-unwrapped --lines 40 2>/dev/null | grep -i -m1 -E 'error|denied|not (allowed|supported|available)|login' || true)
    [ "$created" = 1 ] && herdr pane close "$pane" >/dev/null 2>&1 || true
    die "$agent did not start in $pane within ${wait_s}s: ${why:-no $agent agent seen} — no fallback" 4
  fi
  if [ -n "$found" ]; then sid=$found
  elif [ "$resume" = 1 ] && [ -n "$sid_old" ]; then sid=$sid_old
  else sid=""; echo "herd-spawn: $agent session id of $slice not seen within ${wait_s}s — a later --resume continues the last session in $first" >&2
  fi
fi
agent_field=(); [ "$agent" = claude ] || agent_field=(--field "agent=$agent")
if ! "$here/herd-phase" "$herd" "$slice" working --by "${HERD_SPAWN_BY:-orchestrator}" \
    --field "pane=$pane" --field "session_id=$sid" --field "model=$model" --field "effort=$effort" \
    "${agent_field[@]}" --field "wt=$wt_json" --note "$note" >/dev/null; then
  die "$slice runs in $pane but the working event could not be written — fix with herd-phase by hand" 5
fi

reg=$HOME/.cache/herd-board/${anchor//:/_}.herds
mkdir -p "${reg%/*}"; grep -qxF "$herd" "$reg" 2>/dev/null || echo "$herd" >> "$reg"
command -v herd-board >/dev/null 2>&1 && { herd-board --open --anchor "$anchor" >/dev/null 2>&1 || true; }
echo "$slice $note in $pane (${agent} session ${sid:-?}, $model/$effort)"
