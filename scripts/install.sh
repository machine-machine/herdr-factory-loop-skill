#!/usr/bin/env bash
# install.sh — install the herdr skill (and its dispatch-nudge hook) into one
# or more agent skills dirs.
#
# Usage:
#   ./scripts/install.sh                 # install for all detected agents
#   ./scripts/install.sh --hermes        # ~/.hermes/skills/herdr
#   ./scripts/install.sh --claude        # ~/.claude/skills/herdr
#   ./scripts/install.sh --cursor        # ~/.cursor/skills/herdr
#   ./scripts/install.sh --pi            # ~/.pi/agent/skills/herdr (+ herdr integration + orchestrator extension)
#   ./scripts/install.sh --local         # install from the local repo (no clone)
#   ./scripts/install.sh --no-nudge-hook # skip the UserPromptSubmit/pre_llm_call nudge hook
#   ./scripts/install.sh --no-m2herd-hooks # skip the m2herd SessionStart/PreCompact/PostToolUse hooks, the herd-board PreToolUse hook (and the pi orchestrator extension)
#   ./scripts/install.sh --no-statusline # skip the ctx-bridge statusline registration (claude)
#   ./scripts/install.sh --uninstall
#
# Idempotent. Safe to re-run.
#
# What the nudge hook is: a small script (hooks/herdr-dispatch-nudge.sh) wired
# into Claude Code's UserPromptSubmit hook and Hermes's pre_llm_call shell
# hook. It fires every turn and injects a one-paragraph reminder to consider
# fanning decomposable work out to herdr workers — it never decides or spawns
# anything itself, and it never removes the "propose a plan, get explicit
# confirmation before spawning" rule from skill/SKILL.md §9/§11/§13. Installed
# by default for claude/hermes; skipped for cursor (no shell-hook mechanism).
# Before editing a live settings.json/config.yaml this script writes a
# timestamped .bak copy alongside it.

set -euo pipefail

REPO_URL="https://github.com/machine-machine/herdr-factory-loop-skill.git"
SKILL_NAME="herdr"
HOOK_NAME="herdr-dispatch-nudge.sh"
CACHE_DIR="${HERMES_SKILL_CACHE_DIR:-$HOME/.cache/herdr-factory-loop-skill}"

usage() {
  sed -n '2,19p' "$0"
  exit "${1:-0}"
}

install_hermes=0
install_claude=0
install_cursor=0
install_pi=0
local_mode=0
uninstall=0
nudge_hook=1
m2herd_hooks=1
statusline=1
for arg in "$@"; do
  case "$arg" in
    --hermes) install_hermes=1 ;;
    --claude) install_claude=1 ;;
    --cursor) install_cursor=1 ;;
    --pi)     install_pi=1 ;;
    --local)  local_mode=1 ;;
    --no-nudge-hook) nudge_hook=0 ;;
    --no-m2herd-hooks) m2herd_hooks=0 ;;
    --no-statusline) statusline=0 ;;
    --uninstall) uninstall=1 ;;
    -h|--help) usage 0 ;;
    *) echo "Unknown arg: $arg" >&2; usage 1 ;;
  esac
done

# Default: install for all supported agents if no agent flag was given.
# pi is opt-in-by-detection: only when the binary is actually present, so a
# no-flag run never creates ~/.pi for someone who does not use pi.
if [ "$install_hermes" -eq 0 ] && [ "$install_claude" -eq 0 ] && [ "$install_cursor" -eq 0 ] && [ "$install_pi" -eq 0 ]; then
  install_hermes=1
  install_claude=1
  install_cursor=1
  if command -v pi >/dev/null 2>&1 || [ -d "$HOME/.pi/agent" ]; then install_pi=1; fi
fi

# Resolve the skill source path.
# When run from inside a checkout of this repo (skill/SKILL.md next to
# scripts/), default to --local so we install the checkout, not GitHub HEAD.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ "$local_mode" -eq 0 ] && [ -f "$SCRIPT_DIR/../skill/SKILL.md" ]; then
  echo "Detected a local checkout at $(cd "$SCRIPT_DIR/.." && pwd) — using it (implied --local, no clone/pull; run via curl|bash for remote mode)."
  local_mode=1
fi
if [ "$local_mode" -eq 1 ]; then
  SKILL_SRC="$SCRIPT_DIR/../skill"
  HOOKS_SRC_DIR="$SCRIPT_DIR/../hooks"
  SCRIPTS_SRC_DIR="$SCRIPT_DIR"
  if [ ! -f "$SKILL_SRC/SKILL.md" ]; then
    echo "Local install: $SKILL_SRC/SKILL.md not found." >&2
    echo "Run this from inside a clone of the repo, or omit --local." >&2
    exit 1
  fi
elif [ "$uninstall" -eq 1 ]; then
  # Uninstall only removes symlinks — never clone/pull (no network needed).
  SKILL_SRC="$CACHE_DIR/skill"
  HOOKS_SRC_DIR="$CACHE_DIR/hooks"
  SCRIPTS_SRC_DIR="$CACHE_DIR/scripts"
else
  if ! command -v git >/dev/null 2>&1; then
    echo "git is required to fetch the skill in remote mode — install git, or run scripts/install.sh --local from a checkout." >&2
    exit 1
  fi
  if [ ! -d "$CACHE_DIR" ]; then
    echo "Cloning $REPO_URL to $CACHE_DIR ..."
    git clone --depth 1 "$REPO_URL" "$CACHE_DIR"
  elif ! git -C "$CACHE_DIR" rev-parse --git-dir >/dev/null 2>&1; then
    echo "Cache at $CACHE_DIR is not a valid git repo (interrupted clone?) — removing and re-cloning ..."
    rm -rf "$CACHE_DIR"
    git clone --depth 1 "$REPO_URL" "$CACHE_DIR"
  else
    echo "Updating existing clone at $CACHE_DIR ..."
    if git -C "$CACHE_DIR" symbolic-ref --quiet HEAD >/dev/null 2>&1; then
      git -C "$CACHE_DIR" pull --ff-only
    else
      # detached = the engine follows releases (m2herd self-update): forward to the newest release
      # tag, never onto main's untagged head (a pull would put it there and auto-update would stay)
      bash "$CACHE_DIR/scripts/m2herd.sh" self-update || echo "self-update did not move the engine (see above) — installing what is checked out"
    fi
  fi
  SKILL_SRC="$CACHE_DIR/skill"
  HOOKS_SRC_DIR="$CACHE_DIR/hooks"
  SCRIPTS_SRC_DIR="$CACHE_DIR/scripts"
fi

install_one() {
  local target_dir="$1"
  local label="$2"
  local link="$target_dir/$SKILL_NAME"
  if [ "$uninstall" -eq 1 ]; then
    if [ -L "$link" ]; then
      rm "$link"
      echo "[$label] removed symlink $link"
    elif [ -d "$link" ]; then
      echo "[$label] WARNING: $link is a real directory, not removing (manual cleanup required)" >&2
    else
      echo "[$label] nothing to remove at $link"
    fi
    return 0
  fi
  mkdir -p "$target_dir"
  # Replace an existing symlink; NEVER delete a real directory/file here —
  # move it to a timestamped sibling so user data survives.
  if [ -L "$link" ]; then
    rm "$link"
  elif [ -e "$link" ]; then
    local bak="$link.bak-$BACKUP_TS"
    mv "$link" "$bak"
    echo "[$label] WARNING: $link was a real directory/file — moved to $bak (nothing deleted)" >&2
  fi
  ln -s "$SKILL_SRC" "$link"
  echo "[$label] linked $link -> $SKILL_SRC"
}

# Symlink a hook script into <agent>/hooks/, independent of whether we can
# also register it (registration needs jq/yq; the file can still land so a
# user can wire it up by hand if a tool is missing). $3 defaults to the nudge
# hook so pre-m2herd call sites keep working unchanged.
install_hook_file() {
  local hooks_dir="$1"
  local label="$2"
  local name="${3:-$HOOK_NAME}"
  local src="$HOOKS_SRC_DIR/$name"
  local link="$hooks_dir/$name"
  if [ "$uninstall" -eq 1 ]; then
    [ -L "$link" ] && rm "$link" && echo "[$label] removed hook symlink $link"
    return 0
  fi
  mkdir -p "$hooks_dir"
  if [ -L "$link" ]; then
    rm "$link"
  elif [ -e "$link" ]; then
    mv "$link" "$link.bak-$BACKUP_TS"
    echo "[$label] WARNING: $link was a real file — moved to $link.bak-$BACKUP_TS" >&2
  fi
  ln -s "$src" "$link"
  chmod +x "$src" 2>/dev/null || true
  echo "[$label] linked hook $link -> $src"
}

# One backup per file per run: several registration steps may edit the same
# settings file; the .bak must capture the pre-run original, never an
# intermediate state.
BACKUP_TS="$(date +%Y%m%d%H%M%S)"
backup_file() {
  local f="$1"
  [ -f "$f" ] || return 0
  [ -f "$f.bak-$BACKUP_TS" ] || cp "$f" "$f.bak-$BACKUP_TS"
}

# Track jq tmp files so an aborted run never leaves settings.json.tmp.$$ behind.
TMP_FILES=""
track_tmp() { TMP_FILES="$TMP_FILES $1"; }
cleanup_tmps() { local t; for t in $TMP_FILES; do rm -f "$t"; done; }
trap cleanup_tmps EXIT

# settings_json_ok FILE LABEL — validate before jq-editing. On invalid JSON:
# back up, warn, return 1 so the caller skips registration instead of
# aborting mid-install.
settings_json_ok() {
  local f="$1" label="$2"
  [ -f "$f" ] || return 0
  if ! jq empty "$f" >/dev/null 2>&1; then
    backup_file "$f"
    echo "[$label] WARNING: $f is not valid JSON — backed up to $f.bak-$BACKUP_TS; skipping hook registration there (fix the file and re-run)" >&2
    return 1
  fi
  return 0
}

# --- Claude Code: register in ~/.claude/settings.json .hooks.UserPromptSubmit
register_claude_hook() {
  local hooks_dir="$HOME/.claude/hooks"
  local settings="$HOME/.claude/settings.json"
  local cmd="bash \"$hooks_dir/$HOOK_NAME\""

  if [ "$uninstall" -eq 1 ]; then
    install_hook_file "$hooks_dir" "claude"
    [ -f "$settings" ] || return 0
    if ! command -v jq >/dev/null 2>&1; then
      echo "[claude] jq not found — cannot remove hook entry from $settings automatically" >&2
      return 0
    fi
    settings_json_ok "$settings" claude || return 0
    backup_file "$settings"
    local tmp="$settings.tmp.$$"
    track_tmp "$tmp"
    jq --arg cmd "$cmd" '
      if has("hooks") and (.hooks | has("UserPromptSubmit")) then
        .hooks.UserPromptSubmit |= map(select(any(.hooks[]?; .command == $cmd) | not))
      else . end
    ' "$settings" > "$tmp" && mv "$tmp" "$settings"
    echo "[claude] removed nudge hook entry from $settings"
    return 0
  fi

  install_hook_file "$hooks_dir" "claude"
  [ "$nudge_hook" -eq 1 ] || return 0
  if ! command -v jq >/dev/null 2>&1; then
    echo "[claude] warn: jq not found — skipping settings.json registration (hook file installed, but inactive until wired up manually)" >&2
    return 0
  fi
  settings_json_ok "$settings" claude || return 0
  [ -f "$settings" ] || echo '{}' > "$settings"
  backup_file "$settings"
  local tmp="$settings.tmp.$$"
  track_tmp "$tmp"
  jq --arg cmd "$cmd" '
    .hooks.UserPromptSubmit = ((.hooks.UserPromptSubmit // []) as $arr |
      if ($arr | any(.hooks[]?.command == $cmd)) then $arr
      else $arr + [{"hooks":[{"type":"command","command":$cmd,"timeout":10}]}]
      end)
  ' "$settings" > "$tmp" && mv "$tmp" "$settings"
  echo "[claude] registered nudge hook in $settings (.hooks.UserPromptSubmit)"
}

# --- m2herd (SKILL.md §16): the three Claude Code hooks + PATH symlinks.
# Dedupe AND uninstall are keyed on the hook FILENAME (the contains($name)
# pattern from the nudge fix), not the full command string — the .js command
# embeds a node path that changes across node/nvm upgrades and would otherwise
# re-append a duplicate live entry on every re-install.
M2HERD_SESSION_HOOK="m2herd-session.sh"
M2HERD_PRECOMPACT_HOOK="m2herd-precompact.sh"
M2HERD_BUDGET_HOOK="m2herd-budget.js"
M2HERD_BUDGET_MATCHER="Bash|Edit|Write|MultiEdit|Agent|Task"
# §16.7 herd view: puts the orchestrator's subagents on its herd-board
HERD_BOARD_HOOK="herd-board-subagents.py"
HERD_BOARD_MATCHER="Agent|Task"
# STEER gate (docs/herd-flow-v2.md §8): deterministic nudge on open steering items.
# The hook may spend up to 5s on stdin plus 8s in python (hooks/m2herd-steer-gate.sh); the
# registered timeout must stay above that, or Claude Code kills it and shows a hook error.
M2HERD_STEER_HOOK="m2herd-steer-gate.sh"
M2HERD_STEER_TIMEOUT=15
# prompt optimiser (docs/prompt-forge.md): classifies each turn as followup CONTEXT or
# INTENT and routes it, while a prompt is being authored under .m2herd/prompt/.
M2HERD_PROMPT_HOOK="m2herd-prompt-intent.sh"
M2HERD_PROMPT_TIMEOUT=10

register_m2herd_hooks() {
  local hooks_dir="$HOME/.claude/hooks"
  local settings="$HOME/.claude/settings.json"

  if [ "$uninstall" -eq 1 ]; then
    for h in "$M2HERD_SESSION_HOOK" "$M2HERD_PRECOMPACT_HOOK" "$M2HERD_BUDGET_HOOK" "$HERD_BOARD_HOOK" "$M2HERD_STEER_HOOK" "$M2HERD_PROMPT_HOOK"; do
      install_hook_file "$hooks_dir" "claude" "$h"
    done
    [ -f "$settings" ] || return 0
    if ! command -v jq >/dev/null 2>&1; then
      echo "[claude] jq not found — cannot remove m2herd hook entries from $settings automatically" >&2
      return 0
    fi
    settings_json_ok "$settings" claude || return 0
    backup_file "$settings"
    local tmp="$settings.tmp.$$"
    track_tmp "$tmp"
    # Strip only OUR command from each matcher group; drop a group only when
    # that leaves it empty — foreign hooks a user consolidated into the same
    # group keep theirs.
    jq --arg ss "$M2HERD_SESSION_HOOK" --arg pc "$M2HERD_PRECOMPACT_HOOK" --arg bj "$M2HERD_BUDGET_HOOK" \
       --arg hb "$HERD_BOARD_HOOK" --arg sg "$M2HERD_STEER_HOOK" '
      def strip($ev; $name):
        if .hooks[$ev] then
          .hooks[$ev] = [ .hooks[$ev][]
            | .hooks = [ (.hooks // [])[] | select(((.command // "") | contains($name)) | not) ]
            | select((.hooks | length) > 0) ]
        else . end;
      .hooks = (.hooks // {})
      | strip("SessionStart"; $ss)
      | strip("PreCompact"; $pc)
      | strip("PostToolUse"; $bj)
      | strip("PreToolUse"; $hb)
      | strip("UserPromptSubmit"; $sg)
      | strip("UserPromptSubmit"; $ph)
      | strip("Stop"; $sg)
    ' "$settings" > "$tmp" && mv "$tmp" "$settings"
    echo "[claude] removed m2herd hook entries from $settings"
    return 0
  fi

  for h in "$M2HERD_SESSION_HOOK" "$M2HERD_PRECOMPACT_HOOK" "$M2HERD_BUDGET_HOOK" "$HERD_BOARD_HOOK" "$M2HERD_STEER_HOOK" "$M2HERD_PROMPT_HOOK"; do
    install_hook_file "$hooks_dir" "claude" "$h"
  done
  [ "$m2herd_hooks" -eq 1 ] || return 0
  if ! command -v jq >/dev/null 2>&1; then
    echo "[claude] warn: jq not found — skipping m2herd settings.json registration (hook files installed, but inactive until wired up manually — see SKILL.md §16.5)" >&2
    return 0
  fi
  local budget_ok=1
  if ! command -v node >/dev/null 2>&1; then
    echo "[claude] warn: node not found — skipping the $M2HERD_BUDGET_HOOK PostToolUse hook (SessionStart/PreCompact still registered)" >&2
    budget_ok=0
  fi
  local board_ok=1
  if ! command -v python3 >/dev/null 2>&1; then
    echo "[claude] warn: python3 not found — skipping the $HERD_BOARD_HOOK PreToolUse hook (herd view, §16.7)" >&2
    board_ok=0
  fi
  settings_json_ok "$settings" claude || return 0
  [ -f "$settings" ] || echo '{}' > "$settings"
  backup_file "$settings"
  local tmp="$settings.tmp.$$"
  track_tmp "$tmp"
  jq --arg ss "$M2HERD_SESSION_HOOK" --arg pc "$M2HERD_PRECOMPACT_HOOK" --arg bj "$M2HERD_BUDGET_HOOK" \
     --arg sscmd "bash \"$hooks_dir/$M2HERD_SESSION_HOOK\"" \
     --arg pccmd "bash \"$hooks_dir/$M2HERD_PRECOMPACT_HOOK\"" \
     --arg bjcmd "node \"$hooks_dir/$M2HERD_BUDGET_HOOK\"" \
     --arg matcher "$M2HERD_BUDGET_MATCHER" \
     --arg hb "$HERD_BOARD_HOOK" --arg hbcmd "python3 \"$hooks_dir/$HERD_BOARD_HOOK\"" \
     --arg hbmatcher "$HERD_BOARD_MATCHER" \
     --arg sg "$M2HERD_STEER_HOOK" --arg sgcmd "bash \"$hooks_dir/$M2HERD_STEER_HOOK\"" \
     --argjson sgto "$M2HERD_STEER_TIMEOUT" \
     --arg ph "$M2HERD_PROMPT_HOOK" --arg phcmd "bash \"$hooks_dir/$M2HERD_PROMPT_HOOK\"" \
     --argjson phto "$M2HERD_PROMPT_TIMEOUT" \
     --argjson budget "$budget_ok" --argjson board "$board_ok" '
    def have($ev; $name): [ .hooks[$ev][]?.hooks[]?.command // "" ] | map(contains($name)) | any;
    # an entry an earlier install registered with a too-short timeout is raised, nothing else changes
    def raise($ev; $name; $to):
      if .hooks[$ev] then
        .hooks[$ev] |= map(if .hooks then .hooks |= map(
          if ((.command // "") | contains($name)) and ((.timeout // 0) < $to) then .timeout = $to else . end)
          else . end)
      else . end;
    .hooks = (.hooks // {})
    | (if have("SessionStart"; $ss) then . else
         .hooks.SessionStart = ((.hooks.SessionStart // [])
           + [{"hooks":[{"type":"command","command":$sscmd,"timeout":10}]}]) end)
    | (if have("PreCompact"; $pc) then . else
         .hooks.PreCompact = ((.hooks.PreCompact // [])
           + [{"hooks":[{"type":"command","command":$pccmd,"timeout":10}]}]) end)
    | (if $budget == 0 or have("PostToolUse"; $bj) then . else
         .hooks.PostToolUse = ((.hooks.PostToolUse // [])
           + [{"matcher":$matcher,"hooks":[{"type":"command","command":$bjcmd,"timeout":10}]}]) end)
    | (if $board == 0 or have("PreToolUse"; $hb) then . else
         .hooks.PreToolUse = ((.hooks.PreToolUse // [])
           + [{"matcher":$hbmatcher,"hooks":[{"type":"command","command":$hbcmd,"timeout":5}]}]) end)
    | (if $board == 0 or have("UserPromptSubmit"; $sg) then . else
         .hooks.UserPromptSubmit = ((.hooks.UserPromptSubmit // [])
           + [{"hooks":[{"type":"command","command":$sgcmd,"timeout":$sgto}]}]) end)
    | (if have("UserPromptSubmit"; $ph) then . else
         .hooks.UserPromptSubmit = ((.hooks.UserPromptSubmit // [])
           + [{"hooks":[{"type":"command","command":$phcmd,"timeout":$phto}]}]) end)
    | (if $board == 0 or have("Stop"; $sg) then . else
         .hooks.Stop = ((.hooks.Stop // [])
           + [{"hooks":[{"type":"command","command":($sgcmd + " Stop"),"timeout":$sgto}]}]) end)
    | raise("UserPromptSubmit"; $sg; $sgto) | raise("Stop"; $sg; $sgto)
  ' "$settings" > "$tmp" && mv "$tmp" "$settings"
  echo "[claude] registered m2herd hooks in $settings (SessionStart, PreCompact$([ "$budget_ok" -eq 1 ] && echo ", PostToolUse")$([ "$board_ok" -eq 1 ] && echo ", PreToolUse herd-board, UserPromptSubmit+Stop steer gate"))"
}

# --- Claude Code statusline: ctx-bridge.sh (the context-budget bridge WRITER).
# The whole budget layer reads /tmp/claude-ctx-<session>.json; ctx-bridge is the
# only writer, wired as settings.json .statusLine. Registered ONLY when no
# statusLine is configured yet — an existing one is NEVER clobbered (a note
# explains how to chain manually). Skipped with --no-statusline. Uninstall
# removes the statusLine only when it is ours (matched on the script name).
CTX_BRIDGE_NAME="ctx-bridge.sh"

register_claude_statusline() {
  local settings="$HOME/.claude/settings.json"
  local src="$SCRIPTS_SRC_DIR/$CTX_BRIDGE_NAME"
  local cmd="bash \"$src\""

  if [ "$uninstall" -eq 1 ]; then
    [ -f "$settings" ] || return 0
    if ! command -v jq >/dev/null 2>&1; then
      echo "[claude] jq not found — cannot remove ctx-bridge statusLine from $settings automatically" >&2
      return 0
    fi
    settings_json_ok "$settings" claude || return 0
    if jq -e --arg name "$CTX_BRIDGE_NAME" '(.statusLine.command // "") | contains($name)' "$settings" >/dev/null 2>&1; then
      backup_file "$settings"
      local tmp="$settings.tmp.$$"
      track_tmp "$tmp"
      jq 'del(.statusLine)' "$settings" > "$tmp" && mv "$tmp" "$settings"
      echo "[claude] removed ctx-bridge statusLine from $settings"
    fi
    return 0
  fi

  [ "$statusline" -eq 1 ] || return 0
  if [ ! -f "$src" ]; then
    echo "[claude] warn: $src not found — skipping statusline registration" >&2
    return 0
  fi
  chmod +x "$src" 2>/dev/null || true
  if ! command -v jq >/dev/null 2>&1; then
    echo "[claude] warn: jq not found — skipping statusLine registration. Wire it manually in $settings:" >&2
    echo "  \"statusLine\": {\"type\": \"command\", \"command\": \"$cmd\"}" >&2
    return 0
  fi
  settings_json_ok "$settings" claude || return 0
  [ -f "$settings" ] || echo '{}' > "$settings"
  if jq -e '.statusLine' "$settings" >/dev/null 2>&1; then
    if jq -e --arg name "$CTX_BRIDGE_NAME" '(.statusLine.command // "") | contains($name)' "$settings" >/dev/null 2>&1; then
      echo "[claude] ctx-bridge statusLine already registered in $settings"
    else
      echo "[claude] note: a statusLine is already configured in $settings — NOT clobbering it."
      echo "[claude]       Without ctx-bridge the context-budget hooks stay blind (no /tmp/claude-ctx-<session>.json writer)."
      echo "[claude]       To chain manually, tee the payload through ctx-bridge before your own command, e.g.:"
      echo "[claude]         \"command\": \"tee >(bash \\\"$src\\\" >/dev/null) | <your existing statusline command>\""
    fi
    return 0
  fi
  backup_file "$settings"
  local tmp="$settings.tmp.$$"
  track_tmp "$tmp"
  jq --arg cmd "$cmd" '.statusLine = {"type": "command", "command": $cmd}' "$settings" > "$tmp" && mv "$tmp" "$settings"
  echo "[claude] registered ctx-bridge statusLine in $settings (context-budget bridge writer)"
}

# PATH wiring: any repo can run the m2herd engine, and the hooks find it via
# `command -v m2herd` (degrading silently when absent). The herd flow v2 tools
# (docs/herd-flow-v2.md §4) import herd_events.py from their realpath dir, so
# they are linked, never copied.
M2HERD_BINS=(
  "m2herd.sh=m2herd" "m2herd-up.sh=m2herd-up" "m2herd-migrate=m2herd-migrate"
  "herd-board=herd-board" "herd-spawn.sh=herd-spawn"
  "herd-phase=herd-phase" "herd-watch=herd-watch" "herd-limits=herd-limits" "herd-recover=herd-recover"
  "herd-clash=herd-clash" "herd-merge=herd-merge" "herd-zug=herd-zug" "herd-inbox=herd-inbox" "herd-context=herd-context"
  "m2herd-purge=m2herd-purge" "m2herd-steer=m2herd-steer"
)
install_m2herd_bins() {
  local bin_dir="$HOME/.local/bin"
  local pair
  for pair in "${M2HERD_BINS[@]}"; do
    local src_name="${pair%%=*}" bin_name="${pair#*=}"
    local src="$SCRIPTS_SRC_DIR/$src_name"
    local link="$bin_dir/$bin_name"
    if [ "$uninstall" -eq 1 ]; then
      # only links this installer made (target …/scripts/<src_name> of some checkout); a link of your own stays
      if [ -L "$link" ]; then
        case "$(readlink "$link")" in
          */scripts/"$src_name") rm "$link" && echo "[claude] removed bin symlink $link" ;;
          *) echo "[claude] kept $link — not linked by this installer" ;;
        esac
      fi
      continue
    fi
    if [ ! -f "$src" ]; then
      echo "[claude] warn: $src not found — skipping $bin_name symlink" >&2
      continue
    fi
    mkdir -p "$bin_dir"
    if [ -L "$link" ]; then
      rm -f "$link"
    elif [ -e "$link" ]; then
      # a hand-placed copy (e.g. a locally grown herd-board) is kept, never silently deleted
      mv "$link" "$link.bak-$BACKUP_TS"
      echo "[claude] WARNING: $link was a real file — moved to $link.bak-$BACKUP_TS" >&2
    fi
    ln -s "$src" "$link"
    chmod +x "$src" 2>/dev/null || true
    echo "[claude] linked $link -> $src"
  done

  if [ "$uninstall" -eq 0 ] && [ -e "$bin_dir/herd-review-mark" ]; then
    echo "[claude] note: $bin_dir/herd-review-mark is retired by the v2 herd flow (review_ok events; herd-recover reads its marks once) — left in place"
  fi
  if [ "$uninstall" -eq 0 ]; then
    case ":$PATH:" in
      *":$bin_dir:"*) ;;
      *)
        echo "[claude] WARNING: $bin_dir is not on your PATH — m2herd/m2herd-up won't be found. Add to your shell profile:" >&2
        echo "  export PATH=\"\$HOME/.local/bin:\$PATH\"" >&2
        ;;
    esac
  fi

  # m2herd-tui: pick the prebuilt for this OS/arch (Go, static). Absent prebuilt
  # is fine — `m2herd dashboard --watch` falls back to the bash renderer.
  local os arch tui_src tui_link="$bin_dir/m2herd-tui"
  if [ "$uninstall" -eq 1 ]; then
    [ -L "$tui_link" ] && rm "$tui_link" && echo "[claude] removed bin symlink $tui_link"
    return 0
  fi
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m)"; case "$arch" in x86_64) arch=amd64 ;; aarch64) arch=arm64 ;; esac
  tui_src="$SCRIPTS_SRC_DIR/../prebuilt/m2herd-tui-$os-$arch"
  if [ -f "$tui_src" ]; then
    [ -L "$tui_link" ] || [ -e "$tui_link" ] && rm -f "$tui_link"
    ln -s "$tui_src" "$tui_link"
    chmod +x "$tui_src" 2>/dev/null || true
    echo "[claude] linked $tui_link -> $tui_src"
  else
    echo "[claude] note: no prebuilt m2herd-tui for $os-$arch — dashboard --watch will use the bash renderer"
  fi
}

# --- Hermes: register in ~/.hermes/config.yaml hooks.pre_llm_call (the
# documented Hermes shell-hook schema — NOT the same shape as settings.json).
register_hermes_hook() {
  local hooks_dir="$HOME/.hermes/hooks"
  local config="$HOME/.hermes/config.yaml"
  local cmd="bash \"$hooks_dir/$HOOK_NAME\""

  if [ "$uninstall" -eq 1 ]; then
    install_hook_file "$hooks_dir" "hermes"
    [ -f "$config" ] || return 0
    if ! command -v yq >/dev/null 2>&1; then
      echo "[hermes] yq not found — cannot remove hook entry from $config automatically" >&2
      return 0
    fi
    backup_file "$config"
    CMD_VAL="$cmd" yq eval -i '
      .hooks.pre_llm_call = ((.hooks.pre_llm_call // []) | map(select(.command != strenv(CMD_VAL))))
    ' "$config"
    echo "[hermes] removed nudge hook entry from $config"
    return 0
  fi

  install_hook_file "$hooks_dir" "hermes"
  [ "$nudge_hook" -eq 1 ] || return 0
  if ! command -v yq >/dev/null 2>&1; then
    echo "[hermes] warn: yq (mikefarah/yq v4) not found — skipping config.yaml registration (hook file installed, but inactive until wired up manually). Install: https://github.com/mikefarah/yq" >&2
    return 0
  fi
  [ -f "$config" ] || { mkdir -p "$HOME/.hermes"; echo 'hooks: {}' > "$config"; }
  backup_file "$config"
  local existing
  existing=$(CMD_VAL="$cmd" yq eval '.hooks.pre_llm_call[]? | select(.command == strenv(CMD_VAL)) | .command' "$config" 2>/dev/null || true)
  if [ -z "$existing" ]; then
    CMD_VAL="$cmd" yq eval -i '.hooks.pre_llm_call += [{"command": strenv(CMD_VAL), "timeout": 10}]' "$config"
    echo "[hermes] registered nudge hook in $config (hooks.pre_llm_call)"
  else
    echo "[hermes] nudge hook already registered in $config"
  fi
  echo "[hermes] note: non-interactive runs (gateway/cron) need one of --accept-hooks, HERMES_ACCEPT_HOOKS=1, or hooks_auto_accept: true — otherwise the first-use consent prompt blocks silently. See skill/SKILL.md §14." >&2
}

# --- pi: herdr's own agent-state integration (~/.pi/agent/extensions/).
# m2herd's `watch` sentinel reads herdr's agent_status (idle|working|blocked) to
# decide resume/escalate/collect. For pi that field is only trustworthy once
# herdr's pi integration is installed, so wire it here rather than leaving the
# sentinel reading a default.
register_pi_integration() {
  if ! command -v herdr >/dev/null 2>&1; then
    echo "[pi] WARNING: herdr not on PATH — skipped 'herdr integration install pi'. m2herd's watch sentinel cannot read pi worker state until you run it." >&2
    return 0
  fi
  if [ "$uninstall" -eq 1 ]; then
    herdr integration uninstall pi >/dev/null 2>&1 || echo "[pi] integration uninstall failed (non-fatal)" >&2
    echo "[pi] herdr integration uninstalled"
    return 0
  fi
  if herdr integration status 2>/dev/null | grep -q '^pi: current'; then
    echo "[pi] herdr integration already current"
  else
    # herdr refuses with "pi extension directory not found ... create the
    # extensions directory first" — pi only creates it on demand, so make it here.
    mkdir -p "$HOME/.pi/agent/extensions"
    if herdr integration install pi >/dev/null 2>&1; then
      echo "[pi] herdr integration installed (~/.pi/agent/extensions/herdr-agent-state.ts)"
    else
      echo "[pi] WARNING: 'herdr integration install pi' failed — worker state will read as unknown to watch" >&2
    fi
  fi
  if [ "$m2herd_hooks" -eq 1 ]; then
    echo "[pi] note: pi works as an m2herd WORKER now. As an ORCHESTRATOR it also gets the same live fabric snapshot Claude Code gets — the session_start extension (hooks/m2herd-session.pi.ts wrapping hooks/m2herd-session.sh) is registered next." >&2
  else
    echo "[pi] note: pi works as an m2herd WORKER now. The ORCHESTRATOR session_start extension was skipped (--no-m2herd-hooks); pi reads CLAUDE.md/AGENTS.md natively but gets no live fabric snapshot." >&2
  fi
}

# --- pi orchestrator: the m2herd session_start extension (~/.pi/agent/extensions/m2herd-session/).
# This is the pi equivalent of Claude Code's m2herd SessionStart hook: a pi
# extension (hooks/m2herd-session.pi.ts) that shells out to hooks/m2herd-session.sh
# at session_start and injects the fabric snapshot as system context, so a pi
# ORCHESTRATOR starts oriented the same way Claude Code does. One code path, one
# snapshot format — the extension only wraps the existing bash hook.
#
# Placement: the extension + hook are symlinked into a SUBDIR of
# ~/.pi/agent/extensions/ that intentionally has NO index.ts, so pi does NOT
# auto-discover it (pi only auto-discovers extensions/*.ts and */index.ts — see
# docs/extensions.md §Extension Locations). The extension is loaded SOLELY via
# the ~/.pi/agent/settings.json extensions[] entry registered below. This makes
# --no-m2herd-hooks mean "inactive" (files present but unregistered), exactly
# like the Claude Code m2herd hooks, and keeps the load path single (no
# auto-discovery + settings duplication to dedupe).
M2HERD_PI_EXTENSION="m2herd-session.pi.ts"
M2HERD_PI_HOOK="m2herd-session.sh"
M2HERD_PI_SUBDIR="m2herd-session"

register_pi_extension() {
  local ext_dir="$HOME/.pi/agent/extensions"
  local sub_dir="$ext_dir/$M2HERD_PI_SUBDIR"
  local settings="$HOME/.pi/agent/settings.json"
  local ext_path="$sub_dir/$M2HERD_PI_EXTENSION"

  # Always ensure the dirs exist (herdr integration install also creates
  # ext_dir, but this slice must not depend on it).
  if [ "$uninstall" -ne 1 ]; then
    mkdir -p "$sub_dir"
  fi

  # Symlink the extension and the hook it wraps side-by-side in the subdir.
  # install_hook_file symlinks $HOOKS_SRC_DIR/<name> into <dir>/<name> and
  # removes the symlink on uninstall. Both files share a hooks/ source dir, so
  # the extension resolves the hook next to its own (realpath) location at
  # runtime; the .sh symlink beside it is a fallback.
  install_hook_file "$sub_dir" "pi" "$M2HERD_PI_EXTENSION"
  install_hook_file "$sub_dir" "pi" "$M2HERD_PI_HOOK"

  # Uninstall: strip the settings entry and drop the now-empty subdir. Always
  # done (independent of --no-m2herd-hooks) so a plain --uninstall removes all
  # traces of a prior m2herd_hooks=1 install.
  if [ "$uninstall" -eq 1 ]; then
    if [ -f "$settings" ] && command -v jq >/dev/null 2>&1; then
      settings_json_ok "$settings" pi || return 0
      backup_file "$settings"
      local tmp="$settings.tmp.$$"
      track_tmp "$tmp"
      jq --arg p "$ext_path" '.extensions = ((.extensions // []) | map(select(. != $p)))' \
        "$settings" > "$tmp" && mv "$tmp" "$settings"
      echo "[pi] removed m2herd session_start extension from $settings (extensions[])"
    fi
    rmdir "$sub_dir" 2>/dev/null || true
    return 0
  fi

  # Opt-out: --no-m2herd-hooks leaves the files symlinked but unregistered
  # (inert — not auto-discovered, not in extensions[]), matching the Claude
  # Code m2herd hooks' --no-m2herd-hooks behavior.
  [ "$m2herd_hooks" -eq 1 ] || return 0

  if ! command -v jq >/dev/null 2>&1; then
    echo "[pi] warn: jq not found — extension symlinked into $sub_dir but NOT registered in $settings extensions[] (inactive until wired manually)" >&2
    return 0
  fi
  settings_json_ok "$settings" pi || return 0
  [ -f "$settings" ] || echo '{}' > "$settings"
  backup_file "$settings"
  local tmp="$settings.tmp.$$"
  track_tmp "$tmp"
  # Idempotent: append the absolute path only if it is not already present.
  # This entry is the sole load path (the subdir is not auto-discovered), so it
  # is required — not redundant — for the extension to load.
  jq --arg p "$ext_path" '
    .extensions = ((.extensions // []) as $arr |
      if ($arr | map(select(. == $p)) | length) > 0 then $arr
      else $arr + [$p] end)
  ' "$settings" > "$tmp" && mv "$tmp" "$settings"
  echo "[pi] registered m2herd session_start extension in $settings (extensions[]) — orchestrator fabric snapshot wired for pi"
}

if [ "$install_hermes" -eq 1 ]; then
  install_one "$HOME/.hermes/skills" "hermes"
  register_hermes_hook
  # context-budget layer: wire the Hermes hooks (idempotent self-installer).
  # Resolve via SCRIPTS_SRC_DIR (cache/checkout scripts dir) — dirname "$0"
  # points nowhere useful under curl|bash.
  hooks_installer="$SCRIPTS_SRC_DIR/install-hermes-context.sh"
  if [ -f "$hooks_installer" ]; then
    if [ "$uninstall" -eq 1 ]; then
      bash "$hooks_installer" --uninstall || echo "[hermes] context-budget hooks uninstall failed (non-fatal)" >&2
    else
      bash "$hooks_installer" || echo "[hermes] context-budget hooks install failed (non-fatal)" >&2
    fi
  elif [ "$uninstall" -eq 1 ]; then
    echo "[hermes] note: $hooks_installer not found — skipping context-budget hooks uninstall (remove entries from ~/.hermes/config.yaml manually if present)" >&2
  else
    echo "[hermes] WARNING: $hooks_installer not found — context-budget hooks (SKILL.md §15) NOT installed; re-run after a full clone/update" >&2
  fi
fi
if [ "$install_claude" -eq 1 ]; then
  install_one "$HOME/.claude/skills" "claude"
  register_claude_hook
  register_m2herd_hooks
  register_claude_statusline
  install_m2herd_bins
fi
if [ "$install_cursor" -eq 1 ]; then
  install_one "$HOME/.cursor/skills" "cursor"
  echo "[cursor] note: cursor has no shell-hook mechanism (see shared/goal_support.md) — nudge hook not installed"
fi
if [ "$install_pi" -eq 1 ]; then
  # pi implements the Agent Skills standard and discovers directories containing
  # SKILL.md under ~/.pi/agent/skills/ (docs/skills.md § Locations).
  install_one "$HOME/.pi/agent/skills" "pi"
  register_pi_integration
  register_pi_extension
  install_m2herd_bins
fi

if [ "$uninstall" -eq 1 ]; then
  echo "Uninstall complete."
else
  # a release that changed install.sh or hooks/ asked for exactly this run (m2herd self-update)
  rm -f "$HOME/.cache/m2herd/relink-needed"
  echo "Install complete. Restart your agent session to load the skill."
fi
