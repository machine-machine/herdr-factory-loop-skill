# herdr-factory-loop-skill

Orchestrate a fleet of AI coding agents through **herdr** — the terminal
workspace manager (workspaces → tabs → panes) running on this machine.
Spawn agents, dispatch work, watch lifecycle state (idle/working/blocked),
unblock approval prompts, fan out and converge multi-agent work, and
manage agent integrations.

> Triggered when the user mentions herdr, the fleet, "spawn an agent",
> "what are my agents doing", panes/workspaces/worktrees, herdr
> integrations, or wants an agent to drive other coding agents
> (claude/codex/cursor/opencode/etc.) running in herdr.
>
> Also triggered when an intent arrives over a chat channel
> (Mattermost, Discord, Slack, etc.) and the right response is to
> spin up a parallel **herd** of codex (or mixed) workers to achieve
> the goal — understand the intent first, then fan out concurrent
> workers, converge results, and report back on the same channel.

## Quick start

**Install** — one copy-paste command, from anywhere (symlinks the skill + hooks,
puts `m2herd` / `m2herd-up` / `m2herd-tui` on PATH):

```bash
curl -sSL https://raw.githubusercontent.com/machine-machine/herdr-factory-loop-skill/main/scripts/install.sh | bash
```

**Upgrade** — the exact same command; safe to re-run anytime (ff-only pull of the
existing clone, re-links everything):

```bash
curl -sSL https://raw.githubusercontent.com/machine-machine/herdr-factory-loop-skill/main/scripts/install.sh | bash
```

Once installed it **updates itself**: the m2herd SessionStart hook runs `m2herd self-update --auto`
in the background on every Claude Code session — at most once a day, forward only, to the newest
release tag (prereleases included), never on a dirty or locally changed engine. Log:
`~/.cache/m2herd/update.log`. Opt out with `M2HERD_AUTO_UPDATE=0`; pick the channel with
`M2HERD_UPDATE_CHANNEL=release|stable|main`; headless machines can add the daily
`templates/systemd/m2herd-update.timer`. By hand:

```bash
m2herd self-update            # move to the newest release now (refuses a dirty or diverged tree)
m2herd self-update --check    # only report how far behind the newest release you are
```

**Install from a git checkout** (development / air-gapped):

```bash
git clone https://github.com/machine-machine/herdr-factory-loop-skill.git
cd herdr-factory-loop-skill
./scripts/install.sh          # auto-detects the checkout and installs from it
```

Then set up the whole factory (orchestrator choice + spec-kit + SDD loop) —
the installer keeps its clone at `~/.cache/herdr-factory-loop-skill`:

```bash
bash ~/.cache/herdr-factory-loop-skill/scripts/onboard.sh   # or ./scripts/onboard.sh in a checkout
```

## Typical command flow

The m2herd context fabric (per-repo, Claude Code as main orchestrator):

```
m2herd boot                      # one-command start: init .m2herd/ (warns + recommends `git init` if the folder is not a git repo), sync, resume
m2herd note "…"                  # jot a thought into NOTES.md
m2herd refile --area A           # move live notes into context/A/
m2herd resume | status | next    # where are we / what now
m2herd config list|get|set       # .m2herd/settings.json — who does the work (agents/runners/routing)
m2herd room                      # live TUI over the fabric in THIS terminal (best available viewer)
m2herd-up room                   # (re)start the herdr machineroom pane with a fresh viewer — always latest data (`,` opens the settings editor)
m2herd evolve analyze|proposals|show|apply|reject   # turn failed runs into accepted factory lessons
m2herd eval draft|approve|status # freeze objective checks before builders run
m2herd loop run|status|promote   # best-of-N scored attempts against approved evals
```

`m2herd boot` is the recommended entry point (init + sync + resume in one
command); the older `m2herd init` still exists for finer-grained control.

The worker loop (herdr workspace):

```
m2herd-up up                     # orchestrator pane + machineroom pane in herdr
m2herd-up dispatch --slice S     # worktree + worker + file-protocol task handoff
m2herd-up dispatch --slice S --headless   # cheap non-TUI worker (claude -p / codex exec)
m2herd-up collect --slice S      # wait, harvest report, update overview.json
m2herd-up down --slice S|--all   # tear down pane + worktree (+merged branch); retry = down, then dispatch again
```

The herd view (§16.7) — what a human watching the orchestrator tab sees:

```
herd-spawn <herd-dir> <slice> <worktree>   # worker TUI into tab "herd", registered with the board
herd-board                                 # right third of the orchestrator tab: workers, subagents, ready-to-merge PRs
```

## What is herdr?

herdr is a local CLI + headless server talking over a Unix-domain socket.
You orchestrate the fleet through the `herdr` CLI (which wraps the socket
API) or by speaking JSON to the socket directly. It is the host machine's
shared substrate for running more than one coding agent at a time, in
isolated worktrees, under a single visible window.

This skill teaches an agent how to:

| # | Workflow | When to use it |
|---|----------|----------------|
| 1 | Discover the fleet | "what's running?", "where is agent X?" |
| 2 | Know thyself (CRITICAL) | Before any send/run/close — avoid corrupting your own pane |
| 3 | Spawn an agent | Bring a new claude/codex/cursor/etc. online |
| 4 | Dispatch work | Send a prompt to an agent and submit it |
| 5 | Monitor & wait | Block until an agent reaches a target state |
| 6 | Unblock a stuck agent | Resolve approval/permission prompts |
| 7 | Fan-out → converge | Classic multi-agent parallel pattern |
| 8 | Notify the human | Local desktop notifications |
| 9 | Channel-driven intent → herd | Intent arrives on a chat channel, spin up a parallel herd |
| 10 | Compound the run | Review before reporting, write a run report, promote recurring lessons into this skill |
| 11 | **The factory pipeline** (start here) | One stage-gated path from intent to merge: `m2herd triage` picks quick/standard/full (G0), spec-kit chain + EGM goldfish design review approved by the human (G1), slices from `tasks.md` + cut check (G2), frozen evals (G3, 3.0.0), review loop with optional blind pass (G4), merge on the human's go (G5) — `docs/factory-v3.md` |
| 12 | ICM-steered loop (`herd-loop.sh`) | Make one orchestrator a standing, disk-reconstructible reconciler over a `herd-control/` workspace (folder=desired, socket=observed) |
| 13 | Meta-orchestration (`fleet-loop.sh`) | Be the orchestrator of orchestrators: launch + oversee one orchestrator per mission (each driving its own herd), `/goal`-armed to self-drive — `fleet-control/` |
| 14 | Dispatch nudge (hooks) | Claude Code `UserPromptSubmit` + Hermes `pre_llm_call` hooks that re-check "should this herd?" every turn, by default — proposes a plan, never auto-spawns |
| 15 | Context budgeting & decomposer (Hermes) | keep the orchestrator within a token budget (default GLM-5.2/384k); decompose into budget-sized slice manifests; hooks offload context on demand |
| 16 | m2herd — the Fable main-orchestrator context fabric | Claude Code (Fable) as the MAIN orchestrator: a per-repo, gitignored `.m2herd/` holds the context while the orchestrator holds pointers — note/refile/resume/sync/archive/gist via `m2herd`, a 1-orchestrator + 1-machineroom-pane workspace via `m2herd-up`, three Claude Code hooks as the heartbeat; the herd view (`herd-board` beside the orchestrator, worker TUIs in a `herd` tab, subagents on the board via a PreToolUse hook) |
| 17 | evolve — the factory learns | Run trace bundles (`.m2herd/runs/`) + `m2herd evolve` (analyze/proposals/show/apply/reject): failed runs become reviewable proposals, accepted lessons land in `LESSONS.md` and auto-annotate every later dispatch |
| 18 | eval/loop — objective optimization | Approved evals (`.m2herd/evals/approved/`) are checksummed before use; `m2herd loop run` executes isolated worktree attempts, scores each round, stores artifacts, and `loop promote` applies only the best patch into a clean checkout |

See [`skill/SKILL.md`](./skill/SKILL.md) for the full reference and
[`skill/reference.md`](./skill/reference.md) for verbatim CLI/socket docs.

## Which stack? (stack map)

- **Start here — §11 the factory pipeline**, run by **§16 m2herd** (+ §17 evolve): one path from
  intent to merge with gates G0–G5 ([`docs/factory-v3.md`](./docs/factory-v3.md)); Claude Code
  (Fable) is the main orchestrator, `.m2herd/` holds the context, the v2 herd flow (§16.7) executes.
  This is the actively developed path.
- **Legacy** (kept working, not where new work starts):
  - **§12 / §15 herd-control**: the Hermes-era path — ICM reconciler (`herd-loop.sh`) plus the
    Hermes context-budget layer.
  - **§9 (with §1–§8, §10)**: manual herd recipes — raw herdr orchestration patterns any agent
    can follow by hand, no standing loop.
  - **§13 fleet-control**: multi-mission meta-orchestration — one orchestrator per mission,
    each self-driving its own herd.
- **§18 eval/loop**: the Karpathy-style objective loop — use when a slice has a
  machine-checkable score and the builder must optimize against a judge it cannot edit.
- **Personal layer — LifeOS** (fleet default, [`docs/lifeos.md`](./docs/lifeos.md)): the operator's
  identity, TELOS and personal memory. Installed per human, never per repo; answers *who and why*.
  m2herd stays the repo fabric and answers *where the work stands*. They must not share a hook
  slot without checking the conflict table.
- **Hostile fetching — Scrapling** (fleet skill `scrapling-fleet`, nix-m2o): TLS impersonation and a
  real browser for pages that block `curl`. Use when a page 403s, 429s or needs JS; extract to a
  file, never into the context.

[`CONTRACT-m2herd.md`](./CONTRACT-m2herd.md) is the historical build contract the m2herd herd
was built against (v2.0 era + amendments) — where it disagrees with `skill/SKILL.md` ≥ 2.6.0,
SKILL.md wins.

## Onboarding (recommended): the factory loop

The onboarding TUI sets up the whole factory in one pass — pick your
orchestrator (**Claude Code**, **Hermes**, or **Cursor**), install this skill for it,
install [github/spec-kit](https://github.com/github/spec-kit)'s `specify`
CLI, and establish the SDD loop (`specify init`) in a target repo:

```bash
./scripts/onboard.sh                                                   # interactive
./scripts/onboard.sh --orchestrator claude --repo /path/to/repo --yes  # scripted
```

The choice is recorded in `~/.config/herdr-factory/config.toml`. Once
onboarded, the loop is:

```
/speckit.constitution → /speckit.specify → /speckit.clarify →
/speckit.plan → /speckit.tasks → herd implements [P] tasks →
/speckit.analyze → converge vs spec.md → compound
```

See `skill/SKILL.md` §11 for the full SDD workflow, including how
`tasks.md` `[P]` markers map to parallel herdr workers.

## Install (skill only)

### Quick install (one command)

See the curl one-liner in [Quick start](#quick-start) above. It clones
the repo and symlinks the skill into the right location for Claude
(`~/.claude/skills/herdr/`), Hermes (`~/.hermes/skills/herdr/`), and
Cursor (`~/.cursor/skills/herdr/`). For Claude and Hermes it also wires
up the dispatch-nudge hook (SKILL.md §14) so herding gets (re-)considered
every turn by default — pass `--no-nudge-hook` to skip it.

### Manual install

```bash
git clone https://github.com/machine-machine/herdr-factory-loop-skill.git
cd herdr-factory-loop-skill

# Pick the target agent platform:
ln -s "$(pwd)/skill" ~/.hermes/skills/herdr
# or
ln -s "$(pwd)/skill" ~/.claude/skills/herdr
```

### Update

See the **Upgrade** block in [Quick start](#quick-start): re-run the install
one-liner (on an engine that follows releases it runs `m2herd self-update`, never a pull of main),
or `m2herd self-update` (the SessionStart hook already does this daily). For a manual clone,
`cd herdr-factory-loop-skill && git pull` follows `main` instead of releases — the symlinks stay
valid and the skill is reloaded on the next session.

## Repository layout

```
herdr-factory-loop-skill/
├── README.md                ← you are here
├── CHANGELOG.md             ← version history (semver)
├── CONTRACT-m2herd.md       ← historical m2herd build contract (v2.0 era + amendments; SKILL.md wins on conflict)
├── LICENSE                  ← MIT
├── CONTRIBUTING.md          ← how to propose changes
├── Makefile                 ← TUI build targets: tui (host), tui-release (cross), lint, test
├── .claude-plugin/
│   └── marketplace.json     ← this repo as a Claude Code marketplace: plugins/prompt-forge, plugins/docu-forge
├── plugins/
│   ├── prompt-forge/        ← Claude Code plugin: raw prompt → gradeable prompt (§16.8)
│   └── docu-forge/          ← Claude Code plugin: one sentence → gated animated documentary
├── skill/
│   ├── SKILL.md             ← the skill itself (loaded by the agent)
│   └── reference.md         ← verbatim CLI & socket reference (+ m2herd/m2herd-up CLI surfaces)
├── hooks/
│   ├── herdr-dispatch-nudge.sh  ← per-turn dispatch-nudge hook (SKILL.md §14)
│   ├── herdr-context-budget.js  ← Hermes PostToolUse context-budget hook (§15)
│   ├── herdr-context-session.sh ← Hermes SessionStart budget/pointer hook (§15)
│   ├── m2herd-session.sh        ← Claude Code SessionStart: inject .m2herd/ digest (§16)
│   ├── m2herd-precompact.sh     ← Claude Code PreCompact: refile notes before compaction (§16)
│   ├── m2herd-budget.js         ← Claude Code PostToolUse: budget advisory → offload to .m2herd/ (§16)
│   ├── herd-board-subagents.py  ← Claude Code PreToolUse (Agent|Task): subagents onto the herd-board (§16.7)
│   ├── smoke.sh                 ← hook contract smokes: sample/empty/garbage stdin → exit 0 + valid JSON
│   └── statusline-chain.sh      ← one statusLine slot for two consumers: ctx-bridge writes, LifeOS renders
├── tui/                         ← m2herd-tui source (Go, bubbletea): dashboard + `,` settings editor
├── prebuilt/                    ← committed m2herd-tui binaries (darwin-arm64, linux-amd64, linux-arm64)
├── templates/
│   ├── herd-control/            ← ICM orchestrator workspace scaffold (§12)
│   ├── fleet-control/           ← meta-orchestrator workspace scaffold (§13)
│   ├── herd/COMMON.md           ← worker rules + the status.json contract herd-board reads (§16.7)
│   └── m2herd/                  ← .m2herd/ seeds: overview.json, RESUME.md, NOTES.md, settings.json,
│       ├── evolver/             ←   evolver seeds: LESSONS.md (marker convention) + README (§17)
│       └── runs/                ←   trace-bundle store README (§17)
└── scripts/
    ├── onboard.sh           ← onboarding TUI: orchestrator choice + spec-kit + EGM (pinned) + SDD loop
    ├── m2herd-gate          ← factory pipeline: G0 triage rule table + gate verdicts per run (`m2herd triage`, `m2herd gate`, §11)
    ├── install.sh           ← one-line installer (see Install section)
    ├── herd-loop.sh         ← ICM reconciliation loop over a herd-control/ workspace (§12)
    ├── fleet-loop.sh        ← meta-orchestrator loop over a fleet-control/ workspace (§13)
    ├── context-budget.sh    ← budget detect/status + slice-manifest decomposer (§15)
    ├── install-hermes-context.sh ← wires the Hermes context hooks into ~/.hermes/ (§15)
    ├── m2herd.sh            ← .m2herd/ engine: boot/init/status/note/refile/resume/sync/archive/gist/next/config/evolve/eval/loop/dashboard/self-update/selftest (§16–§18)
    ├── m2herd-up.sh         ← m2herd workspace bootstrap + worker dispatch/collect/down (§16)
    ├── herd-board           ← the herd view panel: workers + subagents + ready-to-merge PRs (§16.7)
    ├── herd-spawn.sh        ← start a worker TUI in the "herd" tab and register it with the board (§16.7)
    └── lint.sh              ← sanity checks on SKILL.md frontmatter & cross-refs
```

## CI

<!-- badge placeholder — enable once the repo has a hosted remote:
[![CI](https://<host>/<owner>/herdr-factory-loop-skill/actions/workflows/ci.yml/badge.svg)](https://<host>/<owner>/herdr-factory-loop-skill/actions/workflows/ci.yml)
-->

Every push and PR to `main` runs `.github/workflows/ci.yml` (mirrored at
`.forgejo/workflows/ci.yml` for Forgejo Actions): shell syntax checks
(`bash -n`), `scripts/lint.sh`, the herdr-free `m2herd.sh selftest`, the hook
contract smokes, an advisory shellcheck pass, and a Go build/vet of `tui/`
with a linux-amd64 `m2herd-tui` artifact. Run the same checks locally with
`make ci` before committing.

## Versioning

This skill follows [Semantic Versioning](https://semver.org/).

- **MAJOR** — breaking change to the workflow or command examples that an
  agent would follow
- **MINOR** — new workflow, new section, new command pattern added
- **PATCH** — typo fix, clarification, reference link fix, metadata update

The current version is declared in the `version` field of the YAML
frontmatter at the top of `skill/SKILL.md` and mirrored in
`CHANGELOG.md`.

## Provenance

Originally copied from a local Claude skills directory and adapted:

- Source: `~/.claude/skills/herdr/SKILL.md` (v0.6.9 of herdr / protocol 13)
- Section 9 (channel-driven herd) added by Hermes Agent session on 2026-06-11

See [`CHANGELOG.md`](./CHANGELOG.md) for the full history.

## Credits

- [github/spec-kit](https://github.com/github/spec-kit) (MIT) — the spec chain of the factory pipeline.
- [google/elephant-goldfish-model](https://github.com/google/elephant-goldfish-model) (Apache-2.0) —
  installed as the `egm` Claude Code plugin at a pinned commit for the G1 goldfish design review;
  the blind review pass applies its zero-context principle. No EGM file is vendored.
- [bmad-code-org/bmad-method](https://github.com/bmad-code-org/bmad-method) (MIT) — ideas only:
  right-sized tracks, role lenses, the role-file structure of `templates/herd/rules/`. Not
  installed; BMad is a trademark of BMad Code, LLC. Details in [`NOTICE`](./NOTICE).

## License

MIT — see [`LICENSE`](./LICENSE).

### Recover an interrupted Codex orchestrator

Run `m2herd resume --yolo` in the original workspace's interactive terminal.
It resumes an exact saved Codex session with approvals/sandbox bypassed and a
recovery prompt that reconciles workers, reports, Git state and mailbox before
continuing the existing task. It does not create panes or redispatch workers.
Plain `m2herd resume` remains a read-only context report.

```bash
m2herd resume --yolo --dry-run                 # inspect selection without launching
m2herd resume --yolo                          # continue in this terminal
m2herd resume --yolo --session <session-uuid>  # explicitly choose a different saved session
```

On first use, select the newest interactive Codex session whose recorded cwd
matches `--dir` (default: current directory); worker/subagent sessions are excluded.
After a real launch, `.m2herd/orchestrator-session.json` pins that UUID so unrelated
newer conversations cannot silently take its place. `--session` explicitly changes
the binding after validating the session belongs to the same workspace.

A workspace lock is held through the native process lifetime. Live Codex processes
in that workspace, missing sessions, unavailable process inspection and unattended
non-TTY launches fail explicitly. This recovery path currently supports Linux and
Codex only. Managed tenant instances must use their identity-aware managed resume
path; they cannot fall back to a native CLI account. No credentials or transcript
contents are written to the recovery receipt. Run recovery from a shell, not as a
tool command inside an already-running Codex orchestrator.
