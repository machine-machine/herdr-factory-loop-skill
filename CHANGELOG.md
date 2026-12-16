# Changelog

All notable changes to this skill are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- **herd-inbox:** Mit `HERD_ORCH_INBOX` schreiben herd-watch und herd-zug ihre Meldungen in eine JSONL-Datei.
  `herd-inbox follow` zeigt neue Meldungen, `tail` die letzten und `add` hängt eine an. Codex- und
  opencode-Worker überlassen die Meldung herd-watch. Das Eingabefeld des Orchestrators bleibt frei.
- **herd-zug: after a finding.** The train wakes the orchestrator and queues an automatic fix round
  (`fix_queued --by merge` with the findings file) for a purely
  mechanical finding: a conflict with main, or red tests only in the files of `auto_fix.tests` (default none).
  At most `auto_fix.max` (default 2) per slice; `max: 0` turns it off.
- **herd-board: merge train and counts.** Under the header "merge train until Fri 11:00Z" (de "Merge-Zug bis …")
  instead of a wave, without a merged count (Merged today lists them). Every lane title carries its true number of
  entries, "Queue (20)", also when a tight panel hides some. Compact mode for tight panels: one line per worker,
  first three queue entries, Ready as one-line state codes with a legend. A running train's `--slices` list counts
  as the merge word for its slices. "Watchdog off since …" in red when `<herd>/waechter.bis` has passed with open
  slices. Missing `HERD_BOARD_*` settings come from `~/.config/herd/board.env`; `--open` reuses an orphaned board
  pane after a restart.
- **herd-spawn: OpenAI plan workers.** `agent: codex` and `agent: opencode` run only on the ChatGPT plan (no
  `OPENAI_*` key). While `$HERD_OPENAI_LIMIT` (default `~/.config/herd/openai-limit`) exists, new Codex/opencode
  starts run as Claude Sonnet; `neu_als=claude` on the last queued/fix_queued event starts a new Claude session in
  the same worktrees instead of resuming. herd-watch ignores codex processes when deciding a slice has reported.
- **herd-zug — Merge-Zug** (`docs/herd-zug.md`): prüft alle review_ok-Slices der Merge-Liste je Repo zusammen
  (main aus dem Cache oder frisch, dann main + alle PR-Köpfe), schreibt ohne neues Rot ein frisches review_ok
  (prs, main, run_id, lows) und mergt alles mit einem `herd-merge`-Paket (`together_with … # zug`). Bei Rot
  Bisektion: die schuldige Einheit geht auf `review_befund` mit Befunddatei, der Rest fährt weiter; Konflikt nur
  mit dem Zug = zurückgestellt. Bewegt sich main während der Prüfung, wird neu geprüft statt veraltet geschrieben.
  Fester Arbeitsbaum je Repo (`_zug`, venv/node_modules bleiben, `deps` nur bei geänderten Abhängigkeiten),
  Temp-Ordner nach jedem Lauf gelöscht, Platte vor dem Lauf geprüft (erst aufräumen, dann warten), main-Cache je
  Baum für jedes Repo (auch UI), Testplatz über die suite-slot-Sperren, `-n 6` bei genug Speicher, sonst `-n 3`.
  `--loop --until --halt` ersetzt eine Schleife wie `merge-plan30h.sh`. Rezepte: `templates/herd/zug.json.example`.
- **G6 staging.** A merge rolls out to staging first, the project's staging check runs against the
  deployed staging after every deploy, and production follows only on the human's verbatim word in
  the current turn (`docs/factory-v3.md` §1, SKILL.md §11.4, `ORCHESTRATOR.md` §8). Events `staged`
  and `prod_go` are reserved; the gate is a rule, not yet enforced by `m2herd gate`.
- `tests/docs/test_rules_templates.py` checks both rules in the worker, orchestrator, task example,
  factory spec and skill.
- herd-board: **parked questions by group** — a line under the header counts what waits:
  the ask file's `offen` entries (`HERD_BOARD_ASK`, chat questions) plus the register's
  `open_questions[].gruppe` (`HERD_BOARD_REGISTER`) as Dev / Together / Infra / Expert team, never
  by person; `HERD_BOARD_ASK_PREVIEW=1` adds the first question. SKILL.md §16.7 "Parked questions".
- herd-board: German board (`HERD_BOARD_LANG=de`), background chains (systemd units) in plain
  words with step, duration and failure reason, gv-loop rounds (`HERD_BOARD_GV_LOOP`), result
  without PR, merge word ✓/⏸, wave header.

### Changed
- **Test first on every track (G3).** New behaviour starts with a new test, or an existing test
  extended with the expected behaviour, that is red on the base sha before any code; the slice is
  built in loops until it is green. `WORKER.md` principle 3 is no longer "where a test can express
  the criterion"; the worker records the red and the green run. Quick runs no longer skip G3
  (`docs/factory-v3.md` §1, SKILL.md §11).
- herd-board: Merged today — title with the count in brackets, then every PR number on its own
  (no `a–b` ranges), grouped by repo; small panels on one line. Dead agents are dropped.

### Fixed
- tests/board: the board test finds bash and coreutils where the host keeps them, so it passes on NixOS too (was 20/32).

## [3.0.0-alpha.7] - 2026-11-27

### Added
- **`scripts/statusline-chain.sh`** — Claude Code has one `statusLine` slot; LifeOS wants the frame,
  the budget bridge wants to write `/tmp/claude-ctx-<sid>.json`. The chain feeds the payload to
  ctx-bridge (output dropped) and lets LifeOS render, so neither is lost.

### Fixed
- NixOS: `LIFEOS_StatusLine.sh` is `#!/bin/bash`, which does not exist there — the chain calls it
  through `bash`, the raw path fails with 126.

## [3.0.0-alpha.6] - 2026-11-27

### Added
- **Fetching row in the stack map** — hostile pages (403/429/JS) go through the `scrapling-fleet`
  skill in nix-m2o: TLS impersonation, real browser, extract to a file. `curl` stays the default
  for JSON and plain pages.

## [3.0.0-alpha.5] - 2026-11-27

LifeOS is a fleet default, documented where an agent will find it: the personal layer answers
*who and why*, m2herd keeps answering *where the work stands*.

### Added
- **`docs/lifeos.md`** — the stack split, the pinned install, and the collision table
  (`statusLine` one-only, additive `SessionStart`/`PreCompact` re-verified after setup, Pulse
  :31337 one per machine, settings diffed). Fleet skill + prerequisites live in nix-m2o
  (`skills/lifeos-fleet`, `bun`, `unzip`).
- **README stack map** — a row for the personal layer so it is not mistaken for the repo fabric.

## [3.0.0-alpha.4] - 2026-11-27

The repo becomes a Claude Code marketplace. `m2herd prompt` ships as an installable plugin
instead of prose to copy, and the animated-documentary method from Felix Riesenberger's second
walkthrough ships beside it as a staged pipeline with a cost gate.

### Added
- **`.claude-plugin/marketplace.json`** — `machine-machine-skills`; install with
  `/plugin marketplace add machine-machine/herdr-factory-loop-skill`.
- **`plugins/prompt-forge`** — skill + `/prompt-forge:forge` command + `prompt-auditor` agent
  (sonnet, read-only). Facts stay verbatim, intents get decomposed, the agent stops grading
  itself. All manifests pass `claude plugin validate`; skill and agent verified live with
  `--plugin-dir`.
- **`plugins/docu-forge`** — brief → sourced research → script (hook inside 15 s) → locked
  character sheet → scene plan → **gate + human approval** → assets → cut → packaging.
  `scripts/docu-gate.sh` (python under a shim, because CSV quoting needs a real parser) fails a
  scene without narration or visual, an unknown character, an uncited fact, an unlisted source,
  a hook over 15 s and a runtime more than 15 % off the brief — verified with a good plan
  (pass) and a deliberately broken one (7 findings, fail).

## [3.0.0-alpha.3] - 2026-11-27

The factory learns to sharpen the prompt before it dispatches one. `m2herd prompt` is a
mechanical optimiser for the orchestrator's intent coaching: it separates **followup information**
(a fact, filed verbatim as CONTEXT) from **a prompt with an intent** (filed as an INTENT and
decomposed), states which of the two a turn is, and refuses a prompt that cannot be graded
(SKILL.md §16.8, `docs/prompt-forge.md`).

### Added
- **`m2herd prompt new|add|classify|show|audit`** — `new "<raw>"` scaffolds `.m2herd/prompt/prompt.md`
  with the four-question interview; `add` routes a delta by deterministic classification
  (`context` verbatim, `intent`, `constraint`, `correction` striking the intent it replaces),
  `--as` overrides; every decision lands in `prompt/ledger.jsonl`; `classify` prints `kind<TAB>basis`.
- **`prompt audit`** — the external check applied to the optimiser itself: exit 1 on a missing
  verifier command, role adjectives without a method, "so schnell wie möglich" without a number,
  or an empty `## Done when`. Mirrors the rule that an agent never grades its own work.
- **`hooks/m2herd-prompt-intent.sh`** — UserPromptSubmit hook; classifies each turn while a prompt
  is under construction and names the branch. Silent outside `.m2herd/` repos, on slash commands
  and on chatter under four words; registered by the installer next to the steer gate.
- **`tests/prompt/test_prompt.py`** — 15 cases over routing, the supersede path, the ledger, the
  audit and the hook.

## [3.0.0-alpha.2] - 2026-11-27

The full track becomes runnable for domain work: triage sends an intent with a domain word to it,
and its G1 runs four zero-context lenses with pinned base shas and copied source texts (SKILL.md
§11.1 / §11.3, `docs/factory-v3.md` §4). The evolver gains the attempt record: an accepted lesson
predicts what stops recurring and the next dispatch grades it (`CONTRACT-m2herd.md` §5). Documents,
one triage rule and the evolver fold; no new command.

### Added
- **A domain word sends work to the full track** (G0): `m2herd triage` reads the project's list
  `<dir>/.m2herd/rules/domain-words.txt` — case-insensitive whole words, `word*` for any ending,
  ü/ö/ä/ß matching ue/oe/ae/ss, paths never matched — and picks **full** when the intent contains
  one; the reason names the word and the `triaged` event carries `domain_words`. The list is read
  as UTF-8 with an optional BOM; an unreadable or non-UTF-8 file fails triage naming the file. The
  skill ships no list. Full is the normal track for domain work.
- **G1 lens rules** — `templates/herd/rules/G1-LENSES.md`: domain, architecture, scope (product +
  zoom-out) and comprehension, each with its question, reading list, never-read list, checks and
  agent type; findings in the `REVIEWER.md` format plus the lens name. Domain reads the cited
  sources copied to `specs/<feature>/sources/`; architecture reads the repos at the base sha with
  `git show` / `git grep`, never a working tree. Domain and architecture run as general subagents
  with a shell, scope and comprehension may run as EGM reviewer types.
- **The full-track G1 round** — `ORCHESTRATOR.md` step 0: pin the base sha per repo at round start
  (copied into `<slice>.repos` at the cut); copy every cited source (a source the orchestrator cannot
  obtain makes the rule provisional — an orchestrator item, never a team ticket); one fresh subagent
  per lens with its section plus the run's paths, shas and sources; one synthesizer step into
  `reviews/g1-<n>.md` (`## Summary` ≤ 40 lines, findings table with a resolution each, operator
  questions with options and one recommendation, cost: tokens, agent minutes, operator minutes,
  question count); every blocking question closed through the register (a recommendation taken is
  a provisional decision; a team-only blocker is one ticket in the project's questions lane plus a
  "held: <slices>" decision); `m2herd gate record … design_review --open <k>`.
- **Factory templates** — `templates/factory/`: `concepts_brief.md` (three sections, ≤ 60 lines),
  `spec-additions.md` (glossary; rules table with scope, source, locator, quoted passage,
  provisional flag), `plan-additions.md` (readers table with the command used and the owner slice;
  the contract section, ≤ 1 page; reserved resources), `REPORT.md` (closing report: one cause per
  blocking finding — spec, cut, domain, code or integration — and blocking questions found at G1
  vs after the first `working` event).
- `tests/docs/test_rules_templates.py` covers the new rules file and the factory templates:
  project-neutral, no placeholders, each lens names only the paths of its own reading list, the
  brief stays under 60 lines, the report has its cause column.
- **evolve attempt record** — proposals carry `model`, `agent`, `predicted: <kind>@<where>`,
  `outcome: pending|fixed|missed`, `outcome_run` and `applied_at`; `evolve analyze` folds applied
  proposals to `fixed`/`missed` when the analyzed run dispatched their slice after the apply and
  ran it to `done`/`failed` (first analyzed qualifying run decides, never rewritten); lesson lines
  gain a `[model=… agent=…]` tag; `evolve proposals` prints
  an `outcome` column (`-` for legacy proposals, which are never folded). `LESSONS.md` stays
  accepted-only. Contract v2.1 §5, SKILL.md §17. Shape after SIM (arXiv 2611.18856).
- **re-dispatch archives the previous attempt** — `m2herd-up` dispatch into an existing
  `runs/<run>/slices/<slice>/` moves `status.json`, `failures.json`, `report.md`, `prompt.md` to
  `attempts/<dispatched_at>/`, so the slice dir (and the outcome fold) describes only the current
  attempt; `failures.json` passthrough signatures keep `at`, and the fold ignores entries dated
  at or before the grading dispatch. Contract §1.

### Changed
- **One home for the lens list**: `docs/factory-v3.md` §4. SKILL.md §11, `ORCHESTRATOR.md` and
  the next-step text of `m2herd triage` point there instead of repeating it. The set is domain,
  architecture, scope and comprehension, not the PRD's product / architecture / UX / QA group
  (§10): a replay of six lenses on three past slices showed unique catches only by domain (with
  the source texts) and architecture (with the repo); QA returns as executable evals at G3.
- SKILL.md §11.1 names domain work as the full track's normal case in the triage prose and the
  track table; §11.3 names the brief and the spec / plan additions per stage and the fixed G1 round.
- `MODELS.md`: the rules-file table gains `G1-LENSES.md` (goldfish row).

## [3.0.0-alpha] - 2026-11-03

The factory pipeline: the four side-by-side orchestration paths become one stage-gated path from
intent to merge (SKILL.md §11, build contract `docs/factory-v3.md`, source PRD `docs/prd/factory-v3.md`).
MAJOR because the workflow agents follow changes: §11 no longer dispatches `tasks.md` by bash, and
§9, §12, §13 and §15 are marked legacy. The compiler (`m2herd cut`), default evals (G3) and the blind
pass on by default follow in 3.0.0.

### Added
- **G0 triage** — `m2herd triage "<intent>" [--files …] [--track T] [--tier T] [--source chat]`
  (`scripts/m2herd-gate`): a fixed rule table (risk words, new-system words, file areas, quick words)
  picks quick / standard / full plus a low / medium / high risk tier, marks the answer UNSURE when
  no rule fired, and records it. `--track` overrides and is recorded; a high-tier run below the full
  track needs `--force --note`; a high-tier chat intent is marked `needs_approval` and `gate status`
  sends it to the STEER inbox first (SEC-4; advisory in the alpha — no gate refuses it yet).
- **Gate events** — `.m2herd/factory/<run>/gates.jsonl`, append-only, written only through
  `herd_events.append_gate` under a lock: `triaged`, `design_review`, `design_ok` with validated
  transitions (a quick run has no G1; re-triage only raises; `design_ok` is the human's, needs their
  words verbatim and a review with no open finding). Invisible to the phase reader.
- **G1 design review** — `m2herd gate record <run> design_review --evidence <findings> --open <n>`,
  `m2herd gate approve <run> G1 --word "…"`, `m2herd gate status` (who acts next, per run).
  ORCHESTRATOR.md gains step 0 "Gates before the herd"; MODELS.md rows for the goldfish and the test
  writer.
- **Blind pass (G4, opt-in)** — review loop arg `blind: true` (spec name `HERD_REVIEW_BLIND`) starts a
  goldfish reviewer beside the main reviewer: task ACs, requirement text, diff and repo only, never
  the worker's report, reviewer context, earlier findings or PR text. Its findings carry
  `source: blind`, go through the same two skeptics, and duplicates of a main finding are kept once
  as `also_blind`. Optional `models.goldfish`. Rules in `templates/herd/rules/GOLDFISH.md`.
- **EGM in onboarding** — `scripts/onboard.sh` step 5 installs the `egm` plugin
  (google/elephant-goldfish-model), compares the installed commit with `EGM_PIN`, records how the
  orchestrator gets fresh subagents (native or a headless `claude -p` worker) and writes an `[egm]`
  block to `~/.config/herdr-factory/config.toml`. spec-kit is pinned the same way (`SPEC_KIT_REF`): a fresh install
  uses it; an existing `specify` is compared with it and a mismatch is warned about, never replaced
  silently; config.toml records both `ref` and `installed`.
- **Auto-update to the newest release** — `m2herd self-update` now moves the engine repo to the
  newest release tag (`M2HERD_UPDATE_CHANNEL=release`, prereleases included; `stable`; `main` keeps
  the old ff-only pull of main). Forward only: an engine at or ahead of the tag stays, one with
  uncommitted changes or commits the tag lacks is refused. A detached engine moves to the tag, a
  checkout of `main` is fast-forwarded to it (stays a branch), any other branch is never moved.
  Only tags on origin count; the installer's shallow clone is unshallowed once so it is not
  mistaken for diverged; a working branch is reported as such and never moved. A release that
  changes `install.sh` or `hooks/` leaves `~/.cache/m2herd/relink-needed`: the dashboard and the
  SessionStart digest show it until `install.sh` runs again, which removes it. Re-running the
  install one-liner on a release-following (detached) engine moves it with `self-update` instead
  of `git pull`, so it never lands on main's untagged head. `--auto` is the routine: quiet, once per
  `M2HERD_UPDATE_INTERVAL_HOURS` (24), one runner at a time, never fails, logs to
  `~/.cache/m2herd/update.log`; `m2herd-session.sh` starts it detached on every session
  (`M2HERD_AUTO_UPDATE=0` opts out); `templates/systemd/m2herd-update.{service,timer}` for machines
  without sessions. The update-status cache gains the target tag as a fourth field (readers use
  the first three); the dashboard row names it. Tests in `tests/update/`.
- `tests/gates/test_gates.py` in `make test-herd`; credits in README, EGM in `NOTICE`.
- The objective loop layer (was Unreleased): `m2herd eval draft|approve|status` freezes
  checks into `.m2herd/evals/approved/<slice>/` with a checksum, and
  `m2herd loop run|status|promote` runs isolated scored attempts, records
  per-round artifacts, and promotes only the best patch into a clean checkout.

### Changed
- **The herd view is "Herd".** Worker TUIs open in the tab `herd` (was `herde`); the German board
  title is "Herd". `herd-spawn`, `herd-limits` and `herd-loop.sh` still recognise a tab labelled
  `herde` (a `herd` tab wins when both exist) unless `HERD_SPAWN_TAB` / `HERD_TAB` names another
  label, so running herds keep their slots across the upgrade.
- herd-board: the Queue lane sits under Working, so the running workers stay at the top (operator
  request 29.10.2026; was a local patch on the installed copy until now).
- SKILL.md §11 rewritten as "The factory pipeline" (G0–G5); the hand-rolled `tasks.md` bash dispatch
  is gone in favour of herd-flow-v2 slices, `herd-phase … queued` and `herd-watch`. README stack map:
  start at §11 + §16; §9, §12, §13, §15 legacy. Skill description gains triage/gate/EGM triggers.
- The dispatch-nudge hook proposes `m2herd triage` before a herd plan.
- `scripts/lint.sh` and the docs test accept a semver prerelease (`3.0.0-alpha`).
- `m2herd help` prints the whole usage header (it stopped at a fixed line 58).

### Fixed
- `fleet-loop.sh tick` reported `MISSION_COMPLETE` for an empty `missions.tsv`; it now waits with
  `AWAITING_SOLO (fill missions.tsv)` (re-done against 3.0 from an unpushed June fix;
  `tests/fleet/test_empty_fleet.sh`).
- Triage: after an UNSURE triage the human's `--track` pick was refused as "lowering"; it may now
  lower the track — or confirm the rule's answer — and `gate status` names the human as the next
  actor of an UNSURE run until they do (found by
  running the pipeline on its own release; confirmed by the blind review and both skeptics).
- Default run ids carry a hash of the whole intent, so two intents sharing their first 40
  characters no longer collapse into one run (main review, confirmed by both skeptics).
- Found by the release review, low: a blind finding on the same spot as a main-reviewer finding
  now keeps the higher severity; `gate record --open` must be ≥ 0; a refused event on an unknown
  run leaves no empty run dir; file areas keep dotfiles (`.github` is not `github`).
- onboard read the EGM install from `~/.claude` even when `CLAUDE_CONFIG_DIR` points elsewhere.
- `m2herd-up selftest` judged the spawned pid before `nohup` had exec'd the command (CI flake).
- `m2herd selftest` failed on any machine with `m2herd-steer` on PATH: the `next` steering line says
  "triage steering" there, not "drain steering".

### Not in this release (see `docs/factory-v3.md` §10)
- No `factory` block in `.m2herd/settings.json` yet: the `m2herd-tui` settings editor would drop it
  on save. It lands with the TUI change and rebuilt `prebuilt/`.
- Gate approvals are not on `herd-board` yet; `m2herd gate status` shows them. There is no
  "Needs you" lane (removed in 2.10); gate rows will follow the Ready-to-merge pattern.

## [2.10.0] - 2026-10-23

### Added
- **STEER: intelligent determinism** (`docs/herd-flow-v2.md` §8): `scripts/m2herd-steer` folds
  `.m2herd/inbox/STEER.md` into stable-keyed items (repeats deduped with first/last seen and count,
  newer watcher states supersede older ones) with an append-only `inbox/steer.ledger.jsonl`
  (`list`, `ack`, `defer`, `pending-count`, `verify`, `compact` to `archives/steer/<YYYY-MM>.md`);
  `hooks/m2herd-steer-gate.sh` (UserPromptSubmit/Stop) injects one rate-limited line while items
  are open; `templates/herd/rules/STEER.md` says how each item ends in exactly one action; tests in
  `tests/steer/`.
- **Herd flow v2** (`docs/herd-flow-v2.md`, the build contract; SKILL.md §16.7): triage → plan +
  queue → worker reports → orchestrator accepts → review loop → clean ✓ or findings back to the
  top of the queue → merge only on the human's go. One schema for every piece:
  - `<herd>/herd.events.jsonl` — append-only phase events (`queued`, `working`, `accepted`,
    `review_running`, `review_ok`, `review_befund`, `fix_queued`, `merged`, `parked`) with
    validated transitions, written only through `scripts/herd-phase` (flock); importable core
    `scripts/herd_events.py`. Live facts (PR heads, panes, overlaps, `reported`, `stale`) are
    computed, never stored.
  - Slice declaration: a `key: value` header in `<slice>.task.md` (`tickets`, `together_with`,
    `stacked_on`, `model`, `effort`, `needs_memory`, `keywords`) and a required base column in
    `<slice>.repos`. Template `templates/herd/task.md.example`.
  - `scripts/herd-watch` (long-running starter: fix rounds before new starts, `stacked_on`
    respected, failed starts stay queued, wakes only `HERD_ORCH_PANE`), `scripts/herd-limits`
    (one budget for workers and review agents: slots, free MB, load), `scripts/herd-clash`
    (overlapping files between live slices), `scripts/herd-context` (the one context file per
    agent and role, with register excerpt via `scripts/register-excerpt.py`),
    `scripts/herd-merge` (package merge on the human's verbatim go: stacked order, API before
    UI, restack with `rebase --onto` + `range-diff`, stops at the first failure),
    `scripts/herd-recover` (reconcile events with panes, sessions and GitHub after a crash;
    one-time migration of v1 herd files; empty git object check).
  - `templates/herd/workflows/` — `review-fix-loop.js` + `review-open-prs.js` moved into the
    skill: they write the review events themselves, pin a `<slice>--review` worktree to the
    accepted sha, run the integration probe again, pick the reviewer model the worker did not
    use, and send findings back to the worker's own session by default.
  - `templates/herd/rules/WORKER.md`, `REVIEWER.md`, `FIXER.md` — role rules generalised from
    two weeks of per-herd COMMON chains (no project names; per-herd values are `{{placeholders}}`
    that `herd-context` fills from `<herd>/ctx.env`). `MODELS.md` — which model and effort for
    which task, with the reason for each row.
  - `scripts/m2herd-migrate` — moves a `.m2herd` fabric into the v2 layout (herd dirs →
    `herden/`, old dispatch → `archives/dispatch/<YYYY-MM>/`, run data → `~/.cache/m2herd/<project>/`,
    runtime state → `~/.m2herd/state/<project>/`, older NOTES months → `archives/notes/`, the
    RESUME tail → `archives/<date>/`). Dry run by default with sizes and every script that still
    names an old path (`--readers` roots plus the fabric's own scripts); `--apply` refuses while
    such readers exist unless `--force-readers`, keeps live herds and files a process holds open
    in place, writes `archives/<date>/INDEX.md`, deletes nothing but `__pycache__`, and checks
    the readers again. `--selftest`; `tests/docs/test_m2herd_migrate_mirror.py` applies it to an
    emptied mirror of a real fabric and proves no file and no NOTES/RESUME line is lost.
- `scripts/m2herd-purge` + `templates/systemd/m2herd-purge.{service,timer}` — weekly purge
  (docs §7.1). Run data in `~/.cache/m2herd/<project>/` is deleted after `HERD_PURGE_RUN_DAYS`
  (14); for herd run data the clock starts at the herd's last `merged` event. Run data found in the
  fabric moves to that cache first. Inside the fabric only caches (`__pycache__`, `*.pyc`, unheld
  locks, empty dirs) are deleted. Files unchanged for `HERD_PURGE_ARCHIVE_DAYS` (30) that no reader
  names (the reader check is imported from `m2herd-migrate`) and that are not on the keep list move
  to `archives/<date>/`, one `INDEX.md` line each. Dry run by default; `--apply` takes a lock and
  writes one NOTES line when it changed something. Settings come from `rules/purge.env` or the
  environment. `--fabrics` runs every fabric in `~/.config/m2herd/fabrics`. Tests in
  `tests/purge/`.

### Changed
- `herd-board` follows the v2 lanes (Needs you, Queue, Working, Ready to merge, Merged today),
  shows `slots n/m (k review)`, model·effort per row and ⇄ clash marks; v1 herd dirs are still
  drawn the old way until `herd-recover` migrates them.
- `herd-spawn` takes `<herd> <slice> [--resume]`: worktrees from `.repos`, model/effort from the
  task header, a recorded session id, no start without a free slot.
- `templates/herd/COMMON.md` is now a short pointer to `templates/herd/rules/` and the `ctx.env`
  keys.
- `install.sh` links `herd-phase`, `herd-watch`, `herd-limits`, `herd-recover`, `herd-clash`,
  `herd-merge`, `herd-context` and `m2herd-migrate` into `~/.local/bin` (idempotent);
  `--uninstall` now removes only links that point at a `scripts/` file of this skill and keeps
  links of your own. A leftover `herd-review-mark` is noted, never touched.
- `herd-spawn` regenerates `<slice>.ctx.worker.md` with `herd-context` before each start when the
  herd uses it (`ctx.env` or an earlier ctx file), so a fix round started by `herd-watch` carries
  the befunde file; `HERD_SPAWN_CONTEXT=0` turns it off. The review loop's Start step writes
  `ctx.reviewer.md` (and `ctx.fixer.md` with `fixBy=fixer`) the same way.
- A `review_ok` without a recorded `main` sha for one of its repos (a migrated v1 sign-off) shows
  as stale on the board, never with a merge word — `herd-merge` refuses it.
- `make test` runs the new offline suites (`make test-herd`); CI runs them too.
- `__pycache__/` and `*.pyc` are ignored; the tracked bytecode files were removed.

### Removed
- Retired by v2 (read once by `herd-recover`, never written again): `herd.map`, `active.txt`,
  `done.txt`, `<slice>.started`, `<slice>.freigabe`, `~/.cache/herd-board/review-state.json`,
  `herd-review-mark`, hand-written sign-offs.

## [2.9.0] - 2026-10-21

### Added
- **The herd view (SKILL.md §16.7)** — what a human watching the orchestrator's tab sees,
  grown over two weeks of daily herds on a production fleet:
  - `scripts/herd-board`: ONE panel in the right third of the orchestrator tab for herd
    workers AND the orchestrator's own subagents. Needs-me first, then running, then
    queued; the pane height is shared evenly (one worker → progress bar, sentence, live
    processes in plain words and its step feed; ten workers → one line each); never cuts a
    line with an ellipsis. Footer: *Ready to merge* (open PRs of finished workers, with
    the orchestrator's sign-off pinned to the PR head sha) and *Merged today*. 16 theme
    colours with one meaning each, `NO_COLOR` respected. `HERD_BOARD_LANG=de|en`,
    `HERD_BOARD_ORG`, `HERD_BOARD_REPOS`. Closes itself after 5 idle minutes. A status file
    that breaks the contract (`null`, a list in `missing`, a number as text) is bent into it,
    and a failing repaint shows an error line instead of ending the board — a dead board pane
    made every hook open another one. `herd-board --selftest` checks both (in `make test`/CI).
  - `scripts/herd-spawn.sh`: starts a worker TUI in the tab `herde` (never as a split
    beside the orchestrator), hands focus back, writes `herd.map`/`active.txt`, registers
    the herd with the board. The prompt goes in as argv, so no `agent prompt` can race the
    TUI; `--permission-mode auto` instead of `--dangerously-skip-permissions`.
  - `hooks/herd-board-subagents.py`: Claude Code PreToolUse hook (`Agent|Task`) that puts
    every main-thread subagent on the board; detached, never blocks the call. Silent in a
    herd worker's pane (listed in a registered `herd.map`), so workers open no boards of their own.
  - `templates/herd/COMMON.md`: worker rules + the `<slice>.status.json` contract.
  - `install.sh` links `herd-board`/`herd-spawn` into `~/.local/bin` and registers the
    hook (skipped with `--no-m2herd-hooks` or without python3).
- Gotchas from the same fleet: stale `ANTHROPIC_API_KEY` shadowing a working login (silent
  401 workers), `Connection refused` retry loops reported as `working`, the Codex update
  prompt blocking workers, memory as the real worker cap (~1.4 GB RSS per Claude TUI),
  herdr server restart recovery, `herdr update` refusing to run inside a pane, the auto-mode
  merge gate, reviewer subagents kept off credentials.

### Changed
- §3/§4 and `reference.md` document the herdr ≥ 0.9 surface: `agent start` needs
  `--kind` + an existing `--pane` and takes flags only (the binary path became the first
  prompt), the agent-name pattern `^[a-z][a-z0-9_-]{0,31}$`, and `agent prompt` replacing
  `agent send`.
- `install.sh` moves a real file found where a bin symlink goes to `<file>.bak-<ts>`
  instead of deleting it.

### Fixed
- `herd-loop.sh` and `fleet-loop.sh` work on herdr 0.9. Both still called the removed
  `agent start --cwd … -- <binary>` (which on 0.9 fails, or sends the binary path as
  the first prompt) and `agent send` (gone, failure swallowed by `|| true`, so every
  pointer was logged as sent and never arrived). They now detect the version once and,
  on 0.9, open the pane themselves and run `agent start <name> --kind <k> --pane <p>
  -- <flags>`, then submit with `agent prompt`; older herdr keeps the old calls.
  Placement follows the herd view: herd-loop workers go to the `herde` tab of the
  loop's own workspace (a workspace of their own when the loop runs outside herdr),
  and the workspaces 0.9's `worktree create` opens on the side are closed (the
  worktree stays on disk); `rotate` opens the successor orchestrator beside the old
  one; fleet-loop opens each mission orchestrator in a workspace labelled with the
  mission. Agent names are normalised to `^[a-z][a-z0-9_-]{0,31}$` (hash suffix when
  cut). `rotate` also never submitted its resume pointer (it sent no Enter) — fixed
  by the same `agent prompt` path.
- m2herd dispatch no longer leaves one herdr workspace per worker. herdr 0.9's
  `worktree create` always opens a workspace (tab + root pane) for the new
  worktree, and also opens the source repo as a workspace when none has it open.
  Dispatch now passes `--no-focus`, captures both, and:
  - pane runner: MOVES the worktree's root pane into the orchestrator tab
    (`herdr pane move --tab --target-pane --split right|down`), which auto-closes
    the emptied workspace; workers stay sub-panes of the orchestrator tab
    (1st → right 50%, then each splits DOWN under the last worker). If the move
    fails it falls back to the old `pane split` and closes the worktree workspace.
  - headless runner: closes the worktree workspace right after creation.
  - orchestrator-unresolved fallback: moves the root pane beside the repo
    workspace's anchor pane (or splits + closes), and closes the worktree
    workspace after the last-resort `agent start` too.
  - a repo workspace that the create call opened as a side effect is closed
    (except in the fallback, where it is the placement target).
  Closing a workspace keeps the git worktree on disk; workspaces that existed
  before the create call, `$HERDR_WORKSPACE_ID`, and any workspace holding
  `$SELF` are never closed.
- Pane workers no longer quit at Claude Code's workspace-trust dialog. A fresh
  worktree is an unseen folder, so Claude opens with "No, exit" preselected; the
  fixed `sleep 2` let the pointer's Enter pick it, the agent exited, and the retry
  typed the task line into the bare shell (`bash: syntax error near unexpected
  token`). Dispatch now waits (≤`M2HERD_BOOT_TIMEOUT`, default 30 s) for the agent
  to register in its pane, answers the trust prompt only for worktrees it created
  under `~/.herdr/worktrees`, and records `state=spawned-no-agent` without typing
  anything when no agent comes up. `submit_pointer` refuses to inject into a pane
  with no registered agent (except prime, which has no herdr integration).
- Pane collect works on herdr 0.9: `agent wait --status` was renamed to
  `--until` (the old flag exits 2 at once, so every pane collect reported a
  timeout and marked a finished worker failed). Collect now waits
  `--until idle --until done`, falling back to `--status idle` on older herdr.
  SKILL.md / reference.md examples updated.

## [2.8.2] - 2026-09-15

### Fixed
- Compact the `SKILL.md` frontmatter `description` from 1,878 to 978 characters.
  The value is single-quoted: the compacted text contains `: ` sequences
  (`machine: spawn`, `Triggers: …`) that YAML would otherwise read as nested
  mappings, so the plain-scalar form failed to parse.
  It had grown past the host's 1,024-char skill-description cap (hosts emit a
  validation warning and load ~2x the description tokens every session). Every
  trigger phrase from the original is preserved verbatim — section names, the
  chat-channel/SDD/meta-orchestration/m2herd triggers, and the m2herd doctrine line.

## [2.8.1] - 2026-09-14

### Fixed
- Detect Pi's installed project-trust and exact-session flags instead of always
  passing `-a` and `--session-id`; this supports both older `--session` builds
  and newer Pi releases that advertise `--approve`/`--session-id`.
- Record the actual detached headless worker PID. Backgrounding the former
  `cd && nohup ...` compound list could record a short-lived shell wrapper and
  leave collection observing the wrong process. Detached workers also receive
  `/dev/null` as stdin so Codex cannot inherit a launcher pipe that disappears
  before startup completes.
- Add a herdr-free `m2herd-up selftest` covering both Pi CLI generations and
  proving the recorded PID belongs to the launched command.
- Pin CI and release builds to the Go 1.26.5 toolchain used by the committed
  prebuilts; a floating `stable` compiler made byte-for-byte checks fail whenever
  Go released a patch update.

## [2.8.0] - 2026-08-07

Adds **Prime Agent** (Prime Intellect's open-source harness) to the worker selection.

### Added
- **`prime` worker agent** across the factory: `m2herd-up dispatch --agent prime`
  (pane + `--headless`), settings routing, and the §9.1 worker table. Binary
  `prime-agent` (Node ≥ 20.6, `curl -fsSL https://app.primeintellect.ai/prime-agent/install.sh | sh`);
  no auto-approve flag needed — prime has no per-tool approval gate. Headless runs
  `prime-agent -p --session-dir <.m2herd/dispatch/<slice>.prime-session>` (plain text
  mode; salvage falls back to the log tail; `--model` only passed when explicitly
  set — prime resolves its own provider default). Resume story: `watch` respawns with
  `-p -c --session-dir <same>`, continuing the per-slice session. Token/cost parsing
  intentionally absent until prime's usage schema is verified — "no cost recorded"
  stays distinct from "free".
- **goal_support.md**: prime row — launch-time `--goal <objective>` + `--autonomous`
  gates; no verified in-TUI `/goal` slash command (fleet-loop re-nudges on idle).

### Notes
- No herdr integration for prime exists yet — pane lifecycle detection is heuristic;
  prefer `--headless` for prime workers until one lands.

## [2.7.2] - 2026-07-30

Adds `pi` as a first-class m2herd worker agent, and unblocks the first dispatch of any wave.

### Added
- **Declared topology — `.m2herd/graph.json` (contract amendment v2.3).** m2herd was always
  a graph (dispatch → worker → verify gate → collect, `watch` as reconciler, `evolve` as the
  slow outer loop, `routing[]` and the watch ladder as conditional edges, `--max-resumes` as
  a bounded cycle) but the topology lived only in the orchestrator's context window, so a
  fresh session recovered goal/notes/areas/runs/lessons from the fabric and never the graph.
  Now it is a file:
  - `m2herd graph lint|show|next`. `lint` reports one finding per line and exits 2 on any
    error: malformed JSON, duplicate or non-token ids, unknown edge endpoints or types,
    bad `kind`, a cycle where an edge omits `max_traversals`, and **overlapping `nodes[].owns`
    between nodes with no `depends_on` path between them** — the parallel-write bug the
    single-owner doctrine exists to prevent. It also prints the sentence form of every
    `depends_on` edge ("A depends on B — B must finish first") so a human can proofread
    direction, the likeliest authoring mistake.
  - `graph next` is the machine seam: bare ready-slice ids on stdout, errors on stderr,
    empty + exit 0 = nothing ready, exit 2 = invalid graph.
  - `m2herd-up dispatch --all` selects via `graph next` and dispatches each slice through
    the **existing** single-slice path (`dispatch()` refactored to `dispatch_one()`), so the
    two modes cannot drift. Stops at `workers.max`, reports deferred slices instead of
    queuing them, skips a ready slice with no task file loudly, and is idempotent — re-run
    after each collect; that is the operating loop.
  - Only two edge types ship: `depends_on` (gates dispatch) and `caused` (provenance).
    `supersedes`/`decided_by` were declined — an edge type with no mechanical consumer is
    decoration. Cycles are legal when declared with `max_traversals`, because agent graphs
    are not DAGs and `watch`'s resume ladder is already one.
  - `graph.json` is read-only to `dispatch`/`collect`/`watch`/the TUI; topology edits ship as
    evolver proposals applied by a human.
- **`evolve analyze` writes `runs/<run-id>/metrics.json`.** Wall clock, summed worker
  seconds, parallel efficiency, critical path by summed duration, and per-slice
  `idle_gap_seconds` — time lost to hand-ordering, which is the empirical case for or against
  widening the graph. All derived from existing `status.json` timestamps; a slice without
  `collected_at` reports `null`, never a fabricated `0`.
- **TUI graph view.** `--graph` on `--once`, plus a live view keyed in the dashboard:
  topological levels, live state glyphs from `workers[]`, dependency lines, `gate`/`human`
  nodes marked not-dispatchable, and tier-3 drill-down into a node's run trace.
- **pi as an ORCHESTRATOR.** `hooks/m2herd-session.pi.ts`, a pi `session_start` extension
  that shells out to the existing `hooks/m2herd-session.sh` and injects its
  `additionalContext` — one code path and one snapshot format for both harnesses, never a
  reimplementation of the digest. Every failure mode (missing hook, timeout, non-zero exit,
  unparseable output) degrades to "no snapshot"; a session with no `.m2herd/` spawns nothing
  at all. Registered by `install.sh --pi`, selectable via `onboard.sh --orchestrator pi`.
- **TUI startup reveal.** `m2herd-tui` now animates an `M2HERD` wordmark into place on
  launch, using one of seven randomly chosen effects (`typewriter`, `scanline`, `rain`,
  `fade`, `crt`, `glitch`, `dissolve`) rendered in half-block cells. The effect set and the
  half-block technique are borrowed from pi's `armin.js` easter egg
  (`@earendil-works/pi-coding-agent`, MIT); the artwork is ours and the state machines are a
  fresh Go implementation. It is decoration and behaves like it: writes nothing, never runs
  in `--once` (hooks and CI keep getting one clean frame), skipped when stdout is not a tty
  or `M2HERD_NO_SPLASH=1`, dismissed by any keypress, and hard-capped at 48 frames so a slow
  terminal cannot leave the dashboard stuck behind it. The snapshot load runs underneath, so
  it costs nothing in time-to-first-data.
- **`pi` worker support** (`@earendil-works/pi-coding-agent`). Accepted by `valid_agent`,
  `settings_validate_agent` and `routing[].agent`. Pane mode runs `pi -a` — `--approve` is
  mandatory, since an interactive pi stops on the project-trust prompt in a fresh worktree
  and the worker would never start. Headless runs
  `pi -p -a --session-id <uuid> --mode json`; because `--session-id` takes an exact id
  (creating it if missing), pi gets the same pre-generated-uuid resume story as claude, so
  `watch` can resume a crashed pi worker. Verified end to end against a real pi 0.83.0:
  dispatch, session continuity across two calls, report salvage and usage parse.
- **`collect` understands pi's JSONL.** Report salvaged from the last `agent_end` event's
  final assistant text; `tokens`/`cost_usd` summed from `turn_end` usage. Local providers
  report `cost: 0` — recorded, not dropped.
- **`scripts/install.sh --pi`** links the skill into `~/.pi/agent/skills/` (pi implements the
  Agent Skills standard) and installs herdr's pi integration, which `watch` needs in order to
  read `agent_status` at all. It also creates `~/.pi/agent/extensions/` first, because
  `herdr integration install pi` refuses when that directory is absent. A no-flag install
  enables pi only when the binary or `~/.pi/agent` is actually present.

### Fixed
- **First worker of a wave could not spawn.** `dispatch` aborted with "split target resolved
  to $SELF — refusing" whenever the orchestrator pane resolved to `$SELF`, which is the
  normal case. The no-workers-yet branch deliberately splits the orchestrator RIGHT 50/50 —
  its own comment says so — and the next line refused exactly that. A split creates a pane
  and never sends keys to or closes the target, and the send/close paths keep their own
  `is_self` guards, so the guard only ever blocked the intended path. Now it refuses only
  when the LAST-WORKER lookup lands on `$SELF`, which does mean resolution went wrong.
- **Headless `--model sonnet` default is claude-only.** It was applied to every agent, so a
  headless pi (default provider `spark-glm` on this host) would have been handed an
  Anthropic model name. codex/opencode/pi now resolve their own defaults.

## [2.7.1] - 2026-07-30

CI-only patch: the TUI's tests now actually run, and both workflows are off the
deprecated Node 20 action runtime.

### Fixed
- **Pane-mode workers now report usage.** Headless runners hand their usage to `collect` on
  stdout; pane workers — the **default** runner — never did, so every pane wave recorded
  `tokens: 0, cost_usd: 0` and `metrics.json`'s spend columns were blind. Each agent does
  keep a per-project session transcript, so `collect` reads it there: claude from
  `~/.claude/projects/<slug>/<session>.jsonl` (Σ `output_tokens`), codex from the
  date-partitioned `~/.codex/sessions/**/rollout-*.jsonl` matched on the recorded `cwd`
  (last cumulative `total_token_usage`), pi from `~/.pi/agent/sessions/--<slug>--/*.jsonl`
  (Σ `usage.output`, plus real `usage.cost.total`). The session id is resolved from herdr
  while the pane still exists, with a newest-transcript fallback. Every lookup is
  best-effort and can never fail a collect. Measured against wave 7, which had reported all
  zeros: graph-engine 173,158 output tokens, graph-dispatch 104,659, graph-tui 12,518,
  pi-orchestrator 76,067.
- **Unknown usage is `null`, not `0`.** `trace_dispatch_write` seeded `tokens: 0, cost_usd: 0`
  and the fresh-status fallback defaulted to `0`, so "nothing recorded" was written as
  "this slice was free" — a different claim, and a false one for a paid wave. Both now write
  `null`, and `metrics.json` propagates `null` instead of coercing to `0`. Only pi reports
  cost, so claude/codex cost stays `null` rather than being invented. Selftest asserts it.
- **`prebuilt/` is now verifiable — reproducible builds + a guard that actually guards.**
  `release.yml` claimed the attached binaries let the committed `prebuilt/` set "be
  cross-checked". It could not: every hash differed. Not a Go version skew (CI and local
  both run 1.26.5) but two embedded-metadata sources — absolute build paths
  (`/home/m2.2/…` vs `/home/runner/work/…`) and Go's default VCS stamping
  (`vcs.revision`/`vcs.time`/`vcs.modified`), which can *never* agree for a committed
  artifact since the prebuilt is built before the commit containing it exists. All builds
  now pass `-trimpath -buildvcs=false`; verified byte-identical from three different
  checkout paths. New `make prebuilt-check` rebuilds all four targets into a scratch dir
  and byte-compares against the committed set, naming any target that drifted; wired into
  `make ci`, the CI go job, and — critically — `release.yml` *before* `tui-release`
  overwrites `prebuilt/`, since a check afterwards would only compare the build against
  itself. Verified in both directions: passes on a clean tree, and fails with
  `DRIFT: m2herd-tui-linux-arm64` when a single byte of a committed binary is flipped.
- **`go test` runs in CI.** `tui/steer_test.go` (5 cases) had never been executed by
  either `make ci` or `.github/workflows/ci.yml` — both stopped at `go build` + `go vet`.
  Both now run `go test ./...` as well. Verified against Go 1.26.5.
- **Workflows off Node 20.** Every run was annotating "Node.js 20 is deprecated ... being
  forced to run on Node.js 24". Bumped `actions/checkout` v4→v7, `actions/setup-go` v5→v7,
  `actions/upload-artifact` v4→v7, `softprops/action-gh-release` v2→v3 — all Node 24
  native, all requiring runner ≥ 2.327.1 (satisfied by `ubuntu-latest`).
- **Stray TUI binaries ignored.** `make tui` writes into `prebuilt/`, so a hand-run
  `go build .` inside `tui/` left an untracked 5.4 MB unstripped binary behind, as did the
  CI artifact step. `tui/m2herd-tui` and `tui/m2herd-tui-*` are now gitignored.

## [2.7.0] - 2026-07-09

Reliability release: the factory now watches its own workers (wave 4), the shell layer is
shellcheck-clean and CI-gated (wave 5), steering moved into the TUI, and releases rebuild
the prebuilts automatically so they can never rot again.

### Added
- **`m2herd-up watch` — the worker sentinel.** A reconcile loop over `workers[]` in
  spawned|working. Per TUI worker each tick: pane text (whitespace-joined so wraps can't
  split a signature) + agent status, then the ladder — crash signature (stream disconnected /
  Transport error / ECONNRESET / Unable to connect to API) while not working → resume nudge;
  rate-limit menu → Enter (stop-and-wait, reset time logged); blocked → escalation only
  (never auto-approve); idle + committed + report → the existing collect path (verify gate
  included); idle + no commit → stall nudge. Resumes are tracked in the trace `status.json`;
  past `--max-resumes` (default 3) the worker is failed via locked write + `failures.json`.
  Headless workers get a pid-alive (start-time verified) + log-tail check; a crash signature
  with no report fails at once (one-shot runners can't resume). `--once` single pass; the
  default loops until all done|failed. Never touches `$SELF` or panes not in `workers[]`.
- **TUI: `?` help overlay + routing/budget/resumes polish** — a help overlay listing every
  key from dashboard/settings/RESUME modal; ROUTING rules gain runner (pane|headless cycle)
  and model (minibuffer) rows matching the 2.6.0 engine schema; the budget row prefers the
  bridge file whose session id matches a live claude session (dim source hint); WORKERS gains
  a resumes column when any current-run slice trace has resumes>0; invalid minibuffer input
  keeps the minibuffer open with the red toast inline instead of silently discarding.
- **TUI: `i`-key steering + ✉ badge** — a one-line `steer>` minibuffer whose Enter appends
  `- [<UTC ts>] <text>` below the STEER.md marker (file created from the template seed when
  absent), under the engine's `<file>.lock` flock convention with same-dir tmp + rename;
  multi-line paste collapses to `; `. The header shows a yellow `✉ N` badge while N steering
  lines wait below the marker for the orchestrator's next drain. Tested down to 20-way
  concurrent appends under `-race`.
- **`m2herd room` / `m2herd-up room`** — `m2herd room` runs the best available watcher
  (Go TUI, else the flicker-free bash watch) in the current terminal; `m2herd-up room`
  ensures the machineroom pane and always (re)starts its viewer so the pane runs the latest
  engine/TUI.
- **CI** — `.github/workflows/ci.yml` + verbatim `.forgejo/workflows/ci.yml`: shell job
  (bash -n, lint, selftest, hook smokes), shellcheck job, go job (build + vet + linux-amd64
  TUI artifact); `make ci` runs the same steps locally. The shellcheck job started advisory
  and is now **gating** (all 37 `-S warning` findings fixed across scripts/ and hooks/).
- **Release automation** — new `release` workflow (GitHub + Forgejo copies) on tag push
  `v*`: builds all four prebuilt targets and attaches them to the release (GitHub via
  softprops/action-gh-release; Forgejo best-effort via its API when a `RELEASE_TOKEN`
  secret exists, warn-and-skip otherwise). New `make release-check` builds every target and
  sanity-runs the host binary (`--once` render against a throwaway fixture).
- **darwin-amd64 prebuilt** joins the committed set — all four `prebuilt/m2herd-tui-*`
  binaries rebuilt for this release (go 1.26.4, includes the `,` settings editor and the
  `i` steer key).

### Fixed
- **Dispatch submit verify** — TUI dispatch now verifies submission after the pointer send:
  status working = submitted; pointer still on screen while idle = re-send Enter (up to 2×).
  The mechanical fix for the `prompt_lost_after_dispatch` factory lesson.

### Changed
- **README quick start** — explicit copy-paste install/upgrade blocks instead of prose.

## [2.6.0] - 2026-07-07

Documentation convergence release: the skill now documents the factory as shipped (waves 1–3
of the m2herd herd), from the code on main rather than from the original contract.

### Added
- **§17 "evolve — the factory learns"** — the continual-harness loop is finally documented:
  trace bundles (`.m2herd/runs/<run-id>/` with run.json, per-slice prompt/report/status),
  `m2herd evolve analyze|proposals|show|apply|reject`, the conservative apply ladder
  (memory/policy/template append lessons; kind `repo` never auto-edits, `--ack-repo` to mark
  applied), and lesson injection — `m2herd-up dispatch` appends a LESSONS.md pointer sentence
  to every worker prompt when accepted lessons exist. Cross-referenced against the unrelated
  `~/.herdr/runs/` run-report store (§10).
- **§16.6 settings layer** — `.m2herd/settings.json` (schema_version 1) + `m2herd config
  list|get|set` (defaults, validation, whole-file jq rewrites), dispatch-side resolution
  precedence (CLI flag → routing rule → workers default → builtin), and the `m2herd-tui` `,`
  settings editor as the single sanctioned read-only exception (config file only, never
  state). The live engine-vs-workspace key drift is documented explicitly.
- **`m2herd-up down` + failure/recovery path** — teardown (pane/worktree/merged-branch,
  `--force`, idempotent), the retry flow (down → dispatch again), collect **state honesty**
  (dead pane / recycled pid / empty report → `failed`, never silently done), and the two new
  `next` ladder rungs (machineroom auto-kick, failed-worker) — a failed worker is no longer
  invisible.
- **`hooks/smoke.sh`** documented (contract hook smokes: sample/empty/garbage stdin →
  exit 0 + valid JSON).
- **README stack map** — explicit selection guidance across the four stacks (§16 m2herd is
  the start-here path; §12/§15 = Hermes era; §9 = manual recipes; §13 = multi-mission meta),
  a completed repository-layout tree (CONTRACT-m2herd.md, Makefile, tui/, prebuilt/,
  templates/m2herd/{evolver,runs}, hooks/smoke.sh), and a link to CONTRACT-m2herd.md as the
  historical build contract.
- **CONTRACT-m2herd.md** — STATUS banner (historical; SKILL.md ≥ 2.6.0 wins on conflict) and
  amendment v2.2 recording the shipped settings layer, TUI editor exception, down/retry,
  collect state honesty, the external ctx-bridge writer, and the smoke.sh obligation.
- **skill/reference.md** — verbatim `m2herd` / `m2herd-up` CLI surfaces.

### Fixed
- **Removed the fake "This install (verified)" table** from SKILL.md (hardcoded macOS path,
  herdr 0.6.9) — replaced with three live check commands (`herdr status`,
  `herdr integration status`, `m2herd selftest`).
- **Documented the missing bridge-file writer honestly** — `/tmp/claude-ctx-<session>.json`
  has readers everywhere (budget hooks, dashboard, `context-budget.sh status`) but NO shipped
  writer; §15.1 now carries a known-gap box instead of implying it works out of the box.
  All documented reader defaults aligned at 384000.
- **Stale claims aligned with code** — machineroom pane command is `m2herd dashboard --watch`
  (cheat sheet still showed the `watch -n 2` fallback); the `next` ladder now lists all nine
  cases in code order; the dashboard "queries herdr ONCE" claim scoped to the WORKERS table;
  §15.4 dedupe is keyed on hook FILENAME (not command string) and the
  `install.sh --hermes` curl|bash silent-skip is called out; §15.1 budget resolution order
  includes the explicit override and cache steps; §15.5 notes `herd-loop.sh rotate` hardcodes
  the `hermes` replacement agent.

## [2.5.1] - 2026-07-04

### Changed
- **README** — the install one-liner is now explicitly documented as the copy-paste
  install-AND-update command (re-run anytime; it ff-pulls the existing clone and re-links
  skill, hooks, and the `m2herd`/`m2herd-up`/`m2herd-tui` PATH symlinks); the Update section
  leads with it and documents `m2herd self-update [--check]` as the built-in engine updater.

## [2.5.0] - 2026-07-04

### Added
- **`m2herd boot`** — the recommended single-command entry point: init (if needed) + sync +
  resume + next, with a git preflight that prints a loud tty-gated yellow warning and a
  `git init` recommendation when the target folder is not a git repository (worker dispatch
  relies on git worktrees). Selftest covers both the non-git and git paths.
- **Worker pane layout (`m2herd-up dispatch`, TUI mode)** — workers are now placed BESIDE the
  orchestrator via `herdr pane split` (never `agent start --split`, the stray-pane bug): the
  orchestrator always keeps the LEFT 50% of its tab; workers share the right half and keep
  subdividing it (1 worker → 50/50; 2 → 25/25 stacked right; each further worker halves the
  last worker pane). Falls back to the old `agent start --no-focus` path when the
  orchestrator pane cannot be resolved.
- **Not-inside-herdr guard (`m2herd-up`)** — `up` and TUI `dispatch` now detect (via a bounded
  ancestor-process walk, no trust in HERDR_* env vars) when they are not running inside a
  herdr pane and warn loudly that panes would spawn into a session nobody is viewing
  (suggesting `herdr` attach, or `--headless` for dispatch). `up` also probes the herdr
  server up-front and fails with a clear "start herdr first" message instead of the cryptic
  "workspace create failed".

### Changed
- **README** — restructured around a Quick start and a new "Typical command flow" centerpiece
  (the m2herd fabric flow and the `m2herd-up` worker loop); install section references the
  one-liner instead of repeating it.

## [2.4.0] - 2026-07-02

### Added
- **`m2herd-tui` (tier 3, Go)** — bubbletea+lipgloss dashboard: correct Unicode cell widths
  (fixes the Linux column shear), adaptive colors, rounded border, `r`/`s`/`q` keys, `--once`
  testable render. Static prebuilts committed for darwin-arm64 / linux-amd64 / linux-arm64;
  install.sh symlinks the platform binary; `dashboard --watch` execs it when present
  (bash renderer remains the fallback and the hook/CI path). Built by a headless sonnet
  worker for $4.86.

## [2.3.1] - 2026-07-02

### Fixed
- **Linux portability in the dashboard.** GNU `stat -f` *succeeds* (filesystem dump) and GNU
  `date -r` means file-mtime, so the BSD-first fallback chains broke on Linux: the budget row
  spilled a filesystem dump into the dashboard and line-401-style integer tests failed. New
  portable helpers (`file_mtime`, `fmt_epoch`, GNU-first) + a numeric guard before every
  integer test; NOTES human dates and the update row now render on both platforms.

## [2.3.0] - 2026-07-02

### Added
- **Auto-kick** — `m2herd next` case: no machineroom tab watching the repo (herdr reachable)
  → `NEXT: bring up the machineroom — run: m2herd-up up --room-only`; suppressed when herdr
  is absent/down or `M2HERD_SKIP_ROOM_CHECK=1`. The SessionStart hook now also injects the
  ORCHESTRATOR MANDATE: NEXT housekeeping (room/sync/refile) is pre-authorized on the first
  turn; worker/worktree/branch spawns still require explicit confirmation.
- **`m2herd-up up --room-only`** — workspace + machineroom only, never an orchestrator pane
  (the auto-kick path: the calling session IS the orchestrator).

## [2.2.0] - 2026-07-02

### Fixed
- **Worker confinement.** The first live headless worker followed the task file's absolute
  path back into the main repo and committed the orchestrator's uncommitted work. dispatch
  (both TUI and headless) now COPIES the task into the worktree (git-excluded), and the
  pointer prompt opens with an explicit confinement line — only the report file may leave
  the worktree.

### Added
- **Headless worker tier** — `m2herd-up dispatch --headless [--model M]`: no pane, no TUI —
  `claude -p` (default sonnet; verified on the Max plan), `codex exec`, or `opencode run`
  nohup'd in the worktree. Log (usage JSON) → `dispatch/<S>.log`, report → `dispatch/<S>.out.md`
  (salvaged from the log's `.result` when missing); `collect` waits on the pid and parses
  `outputTokens`/`costUSD` into `workers[]` (new `mode`/`model`/`pid`/`tokens`/`cost_usd` fields).
- **Dashboard runner column** — WORKERS shows tui vs headless runner + humanized spend
  (`sonnet 12k`).
- **Model-tier policy (SKILL.md §16.3)** — Fable = judgment only (intent, contract, converge);
  sonnet = standard slices + reviews; haiku/codex = mechanical edits. Headless is the default
  for anything that doesn't need mid-flight steering.

## [2.1.0] - 2026-07-02

### Added
- **`m2herd dashboard --watch [--interval N]`** — built-in flicker-free repaint loop (alt-screen,
  hidden cursor, home-cursor redraw instead of `clear` — no more blinking) with tput colors kept
  in watch mode; the machineroom pane now runs this instead of a shell `clear` loop.
- **`m2herd self-update [--check]`** — `--check` fetches the engine repo and caches the
  behind-count in `~/.cache/m2herd/update-status` (the watch loop refreshes it every 10 min);
  the dashboard header renders "N commit(s) behind — run: m2herd self-update" while fresh (<24h).
  Plain `self-update` ff-only-pulls the engine repo, refusing a dirty tree.
- **Dashboard colors + human dates** — cyan branding, magenta `NEXT:` prefix, green/yellow/red
  state words painted AFTER column alignment (padding stays correct), dimmed labels/footer, and
  NOTES timestamps rendered local + human-short (`14:32` today, `Jul 1 14:32` otherwise).

### Changed
- **Notes pane → machineroom.** The m2herd-up tab label is now `machineroom` (old
  `m2herd-notes` label still detected for idempotence).

## [2.0.0] - 2026-07-02

m2herd: the Fable main-orchestrator context fabric. **Claude Code (Fable) is the MAIN
orchestrator**; every repo it orchestrates carries a gitignored `.m2herd/` at the repo root —
the Claude-Code-native superset of the §12/§15 herd-control concepts. Doctrine: **the folder
holds the context, the orchestrator holds pointers**, and the fabric is an **agentic loop —
the machine prompts itself from its own state**. Pillars: the *living harness loop* (the hooks
are the heartbeat, `m2herd next` is the pulse they inject; drift is an error — `sync --check`
exits 3), the *intent coach* (a fuzzy goal is not dispatchable: sharpen it into `goal` +
`done_when` + slices, record `open_questions` instead of guessing), *self-documentation*
(every refile IS the documentation act; nothing lives only in the live window), *memory tiers*
(`.m2herd/` = project working memory, AMS = fleet recall, `~/.claude` = the orchestrator's own
lessons; `gist --push` is the bridge), and *decay discipline* (`archive --area`; living ≠
hoarding). Built as a 4-slice herd against the pre-committed `CONTRACT-m2herd.md` (v1.2).

### Added
- **`scripts/m2herd.sh`** (slice A — the engine) — mechanical, idempotent bash over `.m2herd/`:
  `init` (scaffold from `templates/m2herd/`, gitignore it), `status`, `note` (timestamped append
  to NOTES.md), `refile --area A` (move loose notes below the marker into `context/A/` + update
  `overview.json`), `resume` (RESUME.md + one line per area), `sync` (regenerate `areas[]` from
  the `context/` tree; refresh the RESUME.md skeleton preserving hand-written notes) /
  `sync --check` (drift report, exit 3), `archive --area A` (distill a done area to header +
  ≤10 summary lines, `status: archived`; `deep/` stays lossless), `gist [--push]` (one-paragraph
  project gist; `--push` pipes to `$M2HERD_GIST_CMD`), `next` (the self-prompting primitive: a
  mechanical 7-case priority walk — drift → drain steering (`.m2herd/inbox/STEER.md` content
  below the marker) → uncoached intent → loose notes → collectable worker → first open question →
  compare RESUME vs goal/done_when — printing exactly one `NEXT: ` line, no LLM calls),
  `dashboard` (read-only tier-1 TUI — a pure renderer over existing state, no writes ever: boxed
  header `m2herd · <repo> ── ● <status> · drift ✓|◐`, goal/done_when/budget rows (budget from the
  newest `/tmp/claude-ctx-*.json` bridge file; omitted when none), the `NEXT:` line from the same
  code path as `next`, AREAS and WORKERS side-by-side on a ≥100-col tty (stacked otherwise) with
  staleness ages that make rot visible and a desired-vs-observed workers column — one
  `herdr agent list` read per render, mismatches marked `!`, silent degrade without herdr; herdr
  reads allowed in a watcher pane, herdr mutations forbidden — OPEN QUESTIONS, NOTES tail, and a
  `read-only · steering: .m2herd/inbox/STEER.md` footer; tput colors on a tty, plain when piped;
  one writer, many watchers — future tiers may add fswatch repaint (2) or bubbletea/textual
  navigation (3), never editing; TUI keys' only write is an APPEND below the STEER.md marker,
  drained by the orchestrator via `next`), and `selftest` (tmpdir end-to-end with jq schema
  assertions, incl. `next` cases and a dashboard smoke). `init` also scaffolds
  `.m2herd/inbox/STEER.md` (boilerplate + marker).
  `overview.json` gains optional `done_when` (seeded empty by `init --goal` = "intent not yet
  coached") and `open_questions[]`. `templates/m2herd/` ships the
  `overview.json`/`RESUME.md`/`NOTES.md` seeds with a `<!-- marker -->` line separating
  boilerplate from live content.
- **The three Claude Code hooks** (slice B — the heartbeat), all keyed on `.m2herd/` presence,
  silent-fail, never blocking: `hooks/m2herd-session.sh` (SessionStart: inject a digest —
  overview.json goal/status/areas count + first 30 lines of RESUME.md — plus the output of
  `m2herd next`, so every wake-up = orientation + the next move), `hooks/m2herd-precompact.sh`
  (PreCompact: instruct the model to refresh RESUME.md/overview.json and refile loose NOTES.md
  content into `context/<area>/` BEFORE compaction proceeds), `hooks/m2herd-budget.js`
  (PostToolUse: the 60/75/85% bridge-file budget watcher adapted from `herdr-context-budget.js`,
  advising offload into `.m2herd/context/<area>/` + RESUME.md refresh; envelope always
  `PostToolUse`).
- **`scripts/m2herd-up.sh`** (slice C — the workspace): `up` ensures the fixed workspace shape —
  EXACTLY ONE orchestrator pane (claude) + ONE watcher pane running `watch -n 2 -t "m2herd
  dashboard"` when `m2herd` and `watch` exist (NOTES.md viewer fallback chain otherwise; the
  pane watches, never writes) — and runs `m2herd.sh init` if missing; `dispatch --slice S` worktrees
  `wip/m2herd-<S>`, spawns a worker (claude/codex/cursor), file-protocol-dispatches
  `.m2herd/dispatch/S.task.md`, and records it in `overview.json workers[]`; `collect --slice S`
  waits idle and lands the report in `dispatch/S.out.md`; `--dry-run` prints every herdr/git
  command instead of running it.
- **Docs + wiring** (slice D): `skill/SKILL.md` §16 (doctrine, layout, engine, workspace shape,
  hooks, install) + cheat-sheet row + m2herd trigger phrases in the frontmatter; README
  capability row 16 + repository-layout entries; `scripts/install.sh` registers the three m2herd
  hooks for the **claude** target (`SessionStart`/`PreCompact`/`PostToolUse`, the `.js` with
  matcher `Bash|Edit|Write|MultiEdit|Agent|Task`, all timeout 10) — dedupe AND uninstall keyed on
  hook FILENAME, timestamped `.bak` before edits, `--no-m2herd-hooks` to skip, warn+skip the `.js`
  when `node` is missing — and symlinks `scripts/m2herd.sh` → `~/.local/bin/m2herd` and
  `scripts/m2herd-up.sh` → `~/.local/bin/m2herd-up` (idempotent; `--uninstall` removes) so any
  repo can run the engine and the hooks can find it; `scripts/onboard.sh` step 3 notes the m2herd
  hooks + PATH symlinks ship with the claude install.

Major bump: the default claude install now registers three new hooks (SessionStart, PreCompact,
PostToolUse) and adds two PATH symlinks — a behavior change to `install.sh`'s defaults.

## [1.9.0] - 2026-07-02

### Fixed (merge review)
- `herdr-context-budget.js` no longer flips its envelope to `AfterTool` when `GEMINI_API_KEY`
  happens to be exported — always `PostToolUse`.
- `herd-loop.sh rotate` records the new orchestrator pane in `_fleet/orchestrator` (and
  `run --auto-rotate` drops its stale `--orchestrator` override), so a second rotation retires
  the right pane instead of a renumbered stranger; digest deep-dive links now resolve from
  `_fleet/` (`../stages/<stage>/output/<slice>.out`).
- `herdr-context-session.sh` reads stdin with a real timeout (the old `$(cat)` blocked forever
  if the host never closed stdin); its settings entry now carries `timeout: 10` too.
- `install-hermes-context.sh` keys idempotence/uninstall on the hook filename, not the full
  command with the absolute node path (nvm upgrades re-appended duplicates), and uninstall
  strips only our command from a matcher group instead of deleting the whole group.

Dynamic compression: keep summaries in the live window, deep-dives in files. Builds on the v1.8.0
budget layer with a strict division of labor — Hermes compresses the live window lossily, the folder
holds the lossless deep-dives, and a rolling digest + session-rotation bridge the two.

### Added
- **`context-budget.sh summarize` + `compact`** — `summarize --ws WS --stage S --slice X` distills one
  worker's `output/<slice>.out` to a ≤6-line summary (its final "what I did / how I verified" report if
  present, else a head+tail heuristic — never a full-body copy; `--llm "CMD"` pipes the `.out` through
  CMD instead). `compact --ws WS` regenerates `_fleet/context_pointer.md` as a rolling narrative — active
  stage + the digest + slice `context.md` links, links only.
- **Rolling `_fleet/digest.md`** — `herd-loop.sh collect_slice` now summarizes each finished worker's
  result and appends `## <slice>` + the summary + a link to `output/<slice>.out` (append-once per slice,
  idempotent). The digest is the summary; the full `.out` remains the on-disk deep-dive.
- **Session-rotation on CRITICAL** — the `herdr-context-budget.js` hook drops a `_fleet/.needs_rotation`
  sentinel when usage crosses **CRITICAL 85%** (once per crossing); `herd-loop.sh run` detects it and
  emits `STATUS: NEEDS_ROTATION` instead of looping on a saturated window. New `herd-loop.sh rotate --ws WS`
  starts a fresh orchestrator that boots from `_fleet/context_pointer.md` + `digest.md` (via the
  SessionStart hook), retires the old pane, and clears the sentinel — enforced reorg by restart. Refuses
  to close `$SELF`, the new pane, or an empty/unknown pane id; `--dry-run` prints the plan and spawns/closes
  nothing. Opt-in **`herd-loop.sh run --auto-rotate [--orchestrator PANE] [--max-rotations 5]`** rotates
  automatically on `NEEDS_ROTATION` and keeps ticking (capped; a refused rotate is contained so it can't
  crash the loop).
- **Hermes-compressor wiring** — `install-hermes-context.sh --compression on|off` tunes (or disables) the
  `~/.hermes/config.yaml` `compression:` block (`enabled`, `threshold` 0.5, `target_ratio` 0.2,
  `protect_first_n`/`protect_last_n`) to budget-aligned values. Backs up config, touches only those keys,
  idempotent, `--dry-run` diffs. Documents the lossy-live / lossless-folder contract.
- **`skill/SKILL.md` §15.5 (Dynamic compression)** — the division of labor (Hermes compresses the live
  window lossily; the folder holds lossless deep-dives; the rolling `_fleet/digest.md` stores per-slice
  summaries while the full `.out` is the deep-dive; session-rotation on CRITICAL reboots the orchestrator
  from the pointer/digest), plus the `summarize`/`compact` and `--compression` wiring.
- **`templates/herd-control/_config/budget_policy.md`** — compression tiers (Hermes compresses at 50%;
  our hook advises at 60/75/85% and signals rotation at CRITICAL), the digest/deep-dive convention, and
  the `_fleet/.needs_rotation` rotation signal file.

## [1.8.0] - 2026-07-02

Context budgeting: keep the orchestrator inside a token budget — the folder holds the context,
the orchestrator holds pointers.

### Added
- **`scripts/context-budget.sh`** — the decomposer/budget engine (`detect`/`status`/`plan`/
  `pointer`). `detect` resolves `MODEL`/`BUDGET` in order (`herd.conf` → `~/.hermes/config.yaml`
  `model.context_length` → default **GLM-5.2 / 384000**) and prints `SOURCE=`. `status` reads the
  live bridge file (`/tmp/claude-ctx-<session>.json`) for usage vs budget. `plan` splits an intent
  into slices and writes a per-slice context manifest at `stages/<stage>/context/<slice>.md` — file
  **links only**, with a byte/token-estimate header, each sized to fit a budget fraction (default
  `BUDGET × 0.25`); oversized slices are flagged (`fits: NO`), not silently emitted. `pointer`
  regenerates one slice's manifest after a RESCOPE/edit.
- **`hooks/herdr-context-budget.js`** — a Hermes **PostToolUse** hook (awareness + restructure on
  demand). Reads the bridge file + `BUDGET`; on **WARNING 60% / HIGH 75% / CRITICAL 85%** (debounced;
  severity escalation bypasses the debounce) it injects an offload advisory, and on HIGH/CRITICAL
  spills a compact `_fleet/context_pointer.md` (active stage, ledger digest, links to each slice's
  distilled `context.md`) so the orchestrator can drop raw history and reload from the pointer.
  Idempotent spill, silent-fail, `session_id` path-traversal guard, never blocks a tool.
- **`hooks/herdr-context-session.sh`** — a **SessionStart** hook that surfaces `MODEL`/`BUDGET` and
  any existing `_fleet/context_pointer.md`, so a resumed orchestrator starts inside its budget.
- **`scripts/install-hermes-context.sh`** — self-installer for `~/.hermes/`: copies the hooks,
  `jq`-merges their PostToolUse/SessionStart declarations into `settings.json` (keyed by command
  string → idempotent), sets the GLM-5.2/384k default in `config.yaml`, and verifies with
  `hermes hooks doctor`. Backs up config before editing; `--dry-run` / `--uninstall` supported.
  Onboarding (§11.0) and `install.sh --hermes` run it automatically for the Hermes orchestrator.
- **`templates/herd-control/_config/budget_policy.md`** — L3 reference for the thresholds and the
  offload doctrine; budget awareness added as a global `AGENT.md` constraint. `herd-loop.sh` `init`
  writes `MODEL`/`BUDGET` (with `--model`/`--budget` overrides) and `gen_prompt` points each worker
  at its slice `context.md` instead of hard-coding a file list.
- **`skill/SKILL.md` §15 (Context budgeting & the decomposer)** — the budget setting and resolution
  order, the `context-budget.sh` decomposer and its budget-sized slice manifests, the two Hermes
  hooks and the offload doctrine, and the self-installer + onboarding wiring.

## [1.7.0] - 2026-07-01

Default-on dispatch nudge: hooks for Claude Code and Hermes that re-check "should this herd?"
every turn, so the fleet gets considered without the user having to say "herdr" first — the
model still proposes a plan and gets explicit confirmation before anything is spawned.

### Added
- **`hooks/herdr-dispatch-nudge.sh`** — a single script wired into Claude Code's
  `UserPromptSubmit` hook and Hermes's `pre_llm_call` shell hook (its documented
  `UserPromptSubmit` equivalent). Fires every turn, discards its input, and always returns the
  same short reminder to check §9/§11/§13 applicability and get confirmation before spawning —
  it never parses the prompt or decides anything itself; that judgment stays with the model.
- **`skill/SKILL.md` §14 (Default-on dispatch nudge)** — documents the hook, why it can't embed
  the decomposability judgment itself, the install/uninstall flow, and the Hermes non-interactive
  consent gotcha (`--accept-hooks` / `HERMES_ACCEPT_HOOKS=1` / `hooks_auto_accept: true`), which
  matters most for exactly the channel-driven case §9 is built for.
- **`scripts/install.sh`** — installs and idempotently registers the hook by default for
  `claude`/`hermes` targets (`--no-nudge-hook` to skip; `--uninstall` cleanly removes the
  registration and symlink). Requires `jq` (Claude) / `yq` v4 (Hermes) for registration; degrades
  to "hook file installed, not wired up" with a warning if either is missing. Takes a
  timestamped `.bak-<ts>` copy of `settings.json`/`config.yaml` before every edit. Cursor is
  skipped (no shell-hook mechanism).
- **`scripts/onboard.sh`** — step 3 now notes that the nudge hook is part of the default install.

## [1.6.1] - 2026-06-19

### Fixed
- **Dispatch race — prompt typed but never submitted.** `submit_prompt` (herd-loop.sh) and
  the orchestrator dispatch sites (fleet-loop.sh) fired `agent send` and `pane send-keys Enter`
  back-to-back. A TUI (claude/codex) needs a beat to render injected text into its input box;
  the Enter raced the text, submitted an empty line, and left the prompt sitting in the input
  unsubmitted. Now settle between the text and the Enter (`SUBMIT_SETTLE`, default 1s) — and in
  fleet-loop.sh the three paired sites are unified behind a single `submit_pane` helper.
- Docs (SKILL.md, reference.md): the dispatch examples, the `send ≠ submit` gotcha, and the
  cheat-sheet now teach the settle-before-Enter step.

## [1.6.0] - 2026-06-19

Meta-orchestration: the orchestrator of orchestrators. A tier above §12 — launch and oversee
orchestrators (each driving its own herd of workers), with `/goal` as the autonomy hook.

### Added
- **`templates/fleet-control/`** — an ICM workspace for the **meta-orchestrator** (tier 0),
  mirroring `herd-control/` one level up: `FLEET.md` (L0 meta identity), `ROUTER.md` (L1),
  `missions.tsv` (the desired orchestrator set — `mission  orchestrator  repo  intent  done_when`),
  `goals/<mission>.md` (each orchestrator's generated charter+goal), two stages
  `01_dispatch` (**fanout**: one orchestrator per mission) and `02_converge` (**solo**:
  cross-mission integration + meta run report), `_config/` (launch / approval / gate policies +
  `goal_support.txt`), `shared/` (architecture, the `/goal` hook), `_fleet/` (observed),
  `inbox/STEER.md` (live steering).
- **`scripts/fleet-loop.sh`** — the meta reconciler. Same folder=desired / socket=observed loop
  as `herd-loop.sh`, but its "workers" are **orchestrators** and its "slices" are **missions**.
  Each `tick`: observe fleet → drain steering → launch an orchestrator per missing mission (in its
  repo, scaffold its herd-control workspace, **arm its `/goal`** to the mission's `done_when`) →
  refresh status from the orchestrator pane **and** its `herd-control/_fleet/active_stage == DONE`
  → auto-approve routine blocks or escalate → collect → gate. Mechanical work only; escalates
  judgment via a `STATUS:` line (`AWAITING_SOLO`/`RECONCILED`/`NEEDS_REVIEW`/`MISSION_COMPLETE`/
  `ADVANCED`/`DONE`). `run` is the standing loop; `inbox/STEER.md` steers it over **missions**.
- **`/goal` autonomy hook** — `fleet-loop.sh` arms each orchestrator's `/goal <done_when>` (a
  session Stop hook) so it self-drives its herd; the meta only re-engages on `blocked`/`done`.
  Per-agent capability matrix (claude/codex ✅, cursor ❌ → re-nudge) in `shared/goal_support.md`
  + overridable via `_config/goal_support.txt`. Hooks all the way down: meta-goal →
  orchestrator-goals → workers.
- **`skill/SKILL.md` §13 (Meta-orchestration)** — the three-tier model, when to use it (a
  portfolio of ≥2 independent missions), the `/goal` hook propagation, the workspace + loop, and
  the discipline rules (no tier reaches two levels down; completion is a disk signal;
  cross-mission merges / prod-deploys escalate to the human).

## [1.5.0] - 2026-06-17

ICM-steered orchestration: the folder is the orchestrator, herdr is the body.

### Added
- **`templates/herd-control/`** — a filesystem-native control workspace built on the
  Interpretable Context Methodology (ICM, arXiv:2603.16021). Layered context
  (`AGENT.md` identity / `ROUTER.md` routing / per-stage `CONTEXT.md` contracts with
  Inputs·Process·Outputs·Verify / `_config`+`shared` reference / `_fleet`+`output`
  working artifacts) and six numbered stages (spec→plan→tasks→implement→analyze→converge).
  The implement stage is **fanout** (workers per `slices.tsv`); the rest are **solo**.
- **`scripts/herd-loop.sh`** — the reconciliation loop. Treats the folder as *desired*
  state and the herdr socket as *observed* state: `observe` snapshots the fleet to
  `_fleet/`, `tick` spawns missing workers (codex/claude/cursor in worktrees), collects
  finished ones, auto-approves routine blocks or escalates the rest (`_config/approve_*.txt`),
  and gates stage advancement. Does the mechanical work; escalates judgment via a `STATUS:`
  line. `run` is the standing loop; `inbox/STEER.md` is the live steering channel
  (PAUSE/RESUME/KILL/RESCOPE/GOTO/NOTE). Fleet observation + dispatch ledger are written to
  disk every tick, keeping the orchestrator state reconstructible from the folder alone.

## [1.4.0] - 2026-06-15

Cursor joins the loop as a first-class orchestrator **and** worker.

### Added
- **Cursor as an orchestrator.** `scripts/onboard.sh` now offers
  `cursor` alongside `claude` and `hermes` (the old `both` choice is
  renamed `all` and still accepted as a legacy alias). Cursor is
  spec-kit-native, so onboarding wires `specify init --here --integration
  cursor` (prompts land in `.cursor/commands/`) and verifies the
  `cursor-agent` CLI in the substrate checks.
- **Cursor as a worker.** `scripts/install.sh` gained `--cursor`
  (symlinks the skill into `~/.cursor/skills/herdr`) and now installs for
  all three agents by default. SKILL.md §9.1 documents the worker
  binary+flag table — cursor workers spawn via
  `herdr agent start cursor -- "$(command -v cursor-agent)" --force`, the
  Cursor analog of `--dangerously-skip-permissions`. §9.2/§11.2 dispatch
  blocks note how to swap codex for a cursor worker.

## [1.3.0] - 2026-06-11

The factory loop becomes spec-driven: spec-kit in front, herdr behind.

### Added
- **scripts/onboard.sh** — onboarding TUI (gum-aware, plain-bash
  fallback). Choose the orchestrator (**Claude Code**, **Hermes**, or
  both), verify the substrate (herdr server, jq, git), install the skill
  for the chosen agent, install spec-kit's `specify` CLI via
  `uv tool install`, run `specify init` in a target repo, and record the
  setup in `~/.config/herdr-factory/config.toml`. Non-interactive mode:
  `--orchestrator <x> --repo <path> --yes`.
  - Detects spec-kit's `--integration` vs legacy `--ai` flag.
  - Hermes is wired via spec-kit's generic integration
    (`--integration generic --integration-options="--commands-dir
    .hermes/commands/"`); Claude via the native claude integration.
- **Section 11: SDD factory loop — spec-kit × herdr**
  - 11.0 Onboarding and orchestrator/integration mapping.
  - 11.1 Stage-by-stage loop table (constitution → specify → clarify →
    plan → tasks → implement → analyze → converge → compound) with the
    gate each stage must pass.
  - 11.2 Dispatch `tasks.md` to the herd — `[P]` tasks become parallel
    workers in their own worktrees; `tasks.md` replaces the ad-hoc
    `/tmp/herd-plan.md`; workers never edit `tasks.md`; `/speckit.analyze`
    runs before the §9.5 review wave; converge verifies against
    `spec.md` acceptance criteria.
  - 11.3 SDD gates: no spec → no herd; `tasks.md` is the only source of
    slices; `[NEEDS CLARIFICATION]` blocks planning; CRITICAL analyze
    findings block the merge; compound grades `[P]` prediction quality.
  - 11.4 When NOT to SDD.
- Quick reference table — rows for onboarding, the SDD loop, and
  orchestrator lookup.
- Frontmatter description — SDD/spec-kit/factory-loop trigger conditions.
- README — onboarding section, repo-layout and workflow-table updates.
- **§4 file protocol** for long prompts and reliable deliverables: prompt
  file → one-line pointer → `wait output --match <sentinel>` → read the
  answer file. `pane read` is for monitoring, the file protocol is for
  deliverables. (Lesson promoted from the ask-fable skill dry runs, per
  §10.3.)
- Gotchas: `agent start` argv[0] must be the binary; result shape is
  `.result.agent.pane_id`; first run in a new cwd can block on the
  folder-trust prompt.

### Fixed
- **All `agent start` examples were broken** — they passed flags alone
  after `--` (e.g. `-- --dangerously-skip-permissions`), which fails with
  "No viable candidates found in PATH". herdr requires the binary as
  argv[0]: `-- "$(command -v claude)" --dangerously-skip-permissions`.
  Verified against herdr 0.6.9 on 2026-06-11. Affected §3, §7, §9.2,
  §9.5, §11.2, and the quick-reference spawn row.
- Pane-id extraction in examples corrected from `.result.pane_id` to
  `.result.agent.pane_id`.

## [1.2.0] - 2026-06-11

Compound-engineering pass, inspired by
[Every's Compound Engineering guide](https://every.to/guides/compound-engineering):
each orchestration run should make the next one easier, not just ship
its own deliverable.

### Added
- **Section 10: Compound — make the next herd cheaper than this one**
  - 10.1 Write a run report per herd (`~/.herdr/runs/<date>-<slug>.md`)
    with splits, reusable prompts, blockers, timings, and a single
    `next time` line.
  - 10.2 Store the gist where the fleet can find it (shared memory
    system if available, `~/.herdr/runs/` otherwise).
  - 10.3 Promote recurring lessons into this skill via PR — a lesson
    merged here is learned once, by every future agent.
- **§9.5 review stage** — spawn parallel reviewer agents (one lens
  each: correctness / security / conventions) on the integration branch
  before posting the summary; fix P1 findings first, carry P2/P3 as
  known issues. New step 6 points converge at §10.
- **§9.1 steps 7–8** — write the herd plan to `/tmp/herd-plan.md`
  before spawning (plans are the source of truth; prompts, summary, and
  run report all derive from it; ack on the channel for risky herds),
  and check `~/.herdr/runs/` / fleet memory for prior art before
  decomposing from scratch.
- Quick reference table — rows for review-before-report and
  compound-a-run; channel-intent row updated with plan + review steps.

## [1.1.0] - 2026-06-11

### Added
- **Section 9: Channel-driven intent → spin up a herdr "herd"** —
  a complete workflow for when an intent arrives over a chat channel
  (Mattermost, Discord, Slack, etc.) and the right response is a parallel
  herd of codex (or mixed) workers.
  - 9.1 Understand the intent first (re-read, identify deliverable,
    ask one focused clarifying question if ambiguous, decompose into
    independent slices, pick base ref, pick worker type)
  - 9.2 Spawn the herd (one worktree per worker, all in parallel,
    `--no-focus` on every worker, tight scoped prompt per worker)
  - 9.3 Monitor the herd (event-driven via `events.subscribe` OR
    per-worker polling loop)
  - 9.4 Unblock workers (auto-approve routine stuff, escalate
    destructive prompts back to the channel)
  - 9.5 Converge (merge wip branches into an integration branch,
    run tests, post summary, optional teardown)
  - 9.6 Channel-style checklist to paste into the channel after launch
  - 9.7 Explicit "when NOT to herd" guardrails
- Quick reference table — new row for the channel-intent → herd flow.
- Frontmatter description — extended trigger conditions to include
  channel-driven intents.

## [1.0.0] - 2026-06-11

### Added
- Initial import of the herdr skill from local Claude skills directory
  (`~/.claude/skills/herdr/SKILL.md`, v0.6.9 of herdr / protocol 13).
- Workflows 1-8: discover the fleet, know thyself, spawn an agent,
  dispatch work, monitor & wait, unblock a stuck agent, fan-out →
  converge, notify the human.
- Full CLI & socket reference (reference.md) covering environment
  variables, server/sessions/workspaces/tabs/worktrees/panes/agents
  methods, integration management, notifications, socket payload
  examples, agent detection internals, and config keys.
- Quick reference table at the bottom of SKILL.md.
- This repo: README, CHANGELOG, LICENSE (MIT), CONTRIBUTING, install
  script, lint script.

[1.3.0]: #130---2026-06-11
[1.2.0]: #120---2026-06-11
[1.1.0]: #110---2026-06-11
[1.0.0]: #100---2026-06-11
