<div align="center">

# Vibecoding Workflow Scaffold

`scaffold` — one command generates a project skeleton built on one rule: **do not trust the AI's claim of completion; turn acceptance into checkable evidence.** A hook refuses the commit instead of reminding the model once more.

[简体中文](README.md) | **English**

[![CI](https://github.com/Blueety/scaffold/actions/workflows/check.yml/badge.svg)](https://github.com/Blueety/scaffold/actions/workflows/check.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Platforms](https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS-lightgrey)
![Shell](https://img.shields.io/badge/shell-bash%203.2%2B-informational)
![Runtime deps](https://img.shields.io/badge/runtime%20deps-none-success)

![Gate demo: green tests but a failed user walkthrough marked DONE — the commit is rejected; set BLOCKED and it passes](assets/demo.en.svg)

<sub>Real terminal output (gate messages are Chinese today — no English translation is invented here): the task journal records `npm test` 12 passed and `walkthrough: failed`, yet its status is `DONE`; `pre-commit` rejects the commit. Setting the status to `BLOCKED` (the only allowed values for `failed`) lets it pass.</sub>

</div>

The most dangerous thing when coding with AI is not that it cannot write code. It is that the result **looks correct**.

`scaffold` exists for one rule: **do not trust the AI's self-reported completion; turn acceptance into checkable evidence.** Three lines of defense:

1. **Planner and implementer are different agents.** They do not share context; the implementer receives only `plan.md` (plus `prd.md` when present) and the project rules, never the planning conversation.
2. **Verification must produce evidence.** Task journals carry actual commands and output; the real user walkthrough is run by tier — implementer, reviewer, or independent verifier — and **green tests do not override a walk that fails**.
3. **Rules are machine gates.** Whatever a machine can check becomes a git hook: `pre-commit` refuses the commit and names the file and field instead of reminding the model again.

Prompt templates and written conventions rely on the model complying; here the rules are executable checks wherever possible. What it generates is markdown and plain POSIX sh: project rules, three role prompts plus a tier guide, ten process skills (including `security-review`), six task templates (including incident `postmortem`), a project profile and release guide, a gate checker (`check-gates.sh` + `.awk`), three git hooks, and an example CI workflow. No language, framework, or dependency — you bring the stack; the skeleton only fixes **how the AI is expected to work**.

> **Language note:** This README is English. The generated project documents, task templates, skills, role prompts, and gate messages are currently Chinese. A complete English edition is on the roadmap. If your team cannot read Chinese, treat this as a translation project first — or do not adopt it yet.

**Where this design came from:** the early version only required interface tests to pass. One project shipped with every interface test green and every real user flow broken — the gap was not assertions, but that nobody had walked through the product from the user's entry point. That added the user-walkthrough layer: T1 implementer self-walks, T2 reviewer walks, T3 independent verifier walks; a failed walk is sent back, and green tests cannot mark it `DONE`. The demo above is that layer refusing a commit.

It assumes you can spawn independent sub-agents (Claude Code, Codex CLI, or any orchestrator with child sessions). Editors without that primitive can use everything else, but planning/implementation separation then falls back to your discipline.

You do three things: generate the project, hand the agent its first instruction, and look at the human checkpoints — **T0 / T1 never interrupt; T2 / T3 twice: approve `plan.md`, read the `review.md` verdict**. The rest is run by the agent per the project's own `AGENTS.md`.

![Four phases: Phase 1 web chat → Phase 2 terminal setup → Phase 3 task run → Phase 4 repeat; check-gates.sh runs on commit, merge, and push](assets/flow.en.svg)

## Contents

- [Why this](#why-this)
- [Who it is for](#who-it-is-for)
- [What a gate actually blocks](#what-a-gate-actually-blocks)
- [See a gate reject in ten minutes](#see-a-gate-reject-in-ten-minutes)
- [What to say to the agent](#what-to-say-to-the-agent)
- [Three things that bite](#three-things-that-bite)
- [Updating a generated project](#updating-a-generated-project)
- [Contributing](#contributing)
- [Other documents](#other-documents)

## Why this

- **Small changes are not slowed down by ceremony.** One or two files with no behavior change is T0: exempt, just do it. T1 lands a `plan.md` and dispatches the implementer without waiting for approval.
- **Large changes cannot self-certify.** T2 / T3 require independent review; the user walkthrough changes hands by tier. A failed walk is sent back and the task cannot be marked `DONE`.
- **Every step leaves an artifact.** The requirement is in `prd.md`, the plan in `plan.md`, verification and walkthrough evidence in `journal.md`, the review verdict in `review.md`. A new session or a new person can pick it up.
- **Lessons do not stay in chat.** Pitfalls go to `docs/pitfalls.md`, decisions to `docs/adr/`, terminology to `CONTEXT.md`; every reminder in a journal must name its destination.

The difference from prompt templates and written conventions is one sentence: **they write the rules down and trust the model; here every rule a machine can check becomes a command, and the hook refuses the commit.** Machines check form, not quality — that boundary is spelled out in the table below.

## Who it is for

**Fits:** individuals or small teams using AI on real projects, with independent sub-agents available; wanting small changes to move without ceremony while large changes get human and machine gates.

**Does not fit — or do not start here:**

- **You need English docs.** Only this README is English; generated project docs, task templates, skills, role prompts, and gate messages are Chinese, and a full English edition is on the roadmap. If your team cannot read Chinese, treat it as a translation project first.
- **One-off scripts and weekend experiments.** The process is bigger than the work.
- **Projects where correctness can only be judged by a human eye and no objective signal can be built.** The skeleton of the process is the gate; no command that can go red means no gate. Visual projects can still fit — an image pixel baseline is an objective signal.
- **Fully unattended runs.** The two checkpoints at T2 / T3 are human by design and cannot be pre-authorized.
- **No sub-agent primitive.** You keep the task directory and the gates, but planning/implementation separation degrades into self-discipline.

You need not adopt all of it at once: `tasks/` plus the gates alone is already a real use. For the reasoning behind these tradeoffs, see [`INTRO.md`](INTRO.md) (Chinese).

## What a gate actually blocks

Not a checklist — a refusal. The table below is what the machine actually blocks (full criteria are in the generated project's `scripts/check-gates.sh` header):

| What is blocked | Why | Who judges |
|---|---|---|
| `plan.md` `tier` / `type`, goal / related files / verification commands, step table, checklist, estimated diff scope | The plan is the implementer's only input; a missing field means the plan cannot constrain the implementation | `check-gates.sh` automatically |
| `journal.md` verification results must contain real content; "should work" is refused | No self-reported completion; evidence must be reviewable | Automatically |
| `journal.md` user-walkthrough form: new-format journals must fill `walkthrough:` and section 12; `walkthrough: failed` requires conclusion "未通过" and forbids status `DONE` / `DONE_WITH_CONCERNS` | A failed walk means not delivered; green tests do not override it | Automatically (form only; the walk itself is run by a human / independent verifier) |
| Every "next time" reminder in `journal.md` must name a destination (`docs` / `adr` / `memory` / `journal`) | Once archived, nobody rereads the journal; a lesson with no destination was never recorded | Automatically |
| `docs/architecture.md` module table vs actual `src/` modules, both directions | Stale living docs send the next person down the wrong map | Automatically |
| `[DEBUG-` leftovers; `shortcut:` markers without both a ceiling and an upgrade trigger | Debug debris and simplifications with no repayment plan become debt | Automatically |
| Relative doc links to nonexistent files; `docs/adr/` `Superseded-By` / `Supersedes` not pointing at each other | Broken links and half-updated decision records mislead the next reader | Automatically |
| `T2` / `T3` tasks must have a complete `review.md`; ≥4 cumulative `src/` files with no `T2` / `T3` declaration are refused as under-reporting | Independent review is not optional; under-reporting is the back door around the checkpoints | Automatically |
| Whether verification commands actually ran, walkthrough quality, planner/implementer separation, reviewer independence, the tier signals a machine cannot see | Judgment and evidence quality cannot be machine-checked | Human / independent reviewer / independent verifier |
| Irreversible external actions (deploy, spending, deleting or overwriting data, permissions/keys, privacy exfiltration, side-effecting third-party requests, requesting new services) | Consequences live outside the system; the machine should not decide for you | You, every time |

Machines check form, not quality; known limitations such as `--no-verify` and `cherry-pick` / `rebase` bypasses, plus implementation details such as the incremental cache, timeout budgets, and `gate.conf`, are documented in [`INTRO.md`](INTRO.md) (Chinese, "四道闸门") and [`WORKFLOW.md`](WORKFLOW.md) (Chinese, "闸门检查器").

## See a gate reject in ten minutes

The shortest path: generate a project, have the agent write a plan, then watch the hook refuse once.

Requires `git`; on Windows PowerShell 5.1+, on Linux / macOS / WSL `bash` (3.2 is enough), `awk`, `sed`. The generated project needs no Node, Python, or any runtime.

```bash
git clone https://github.com/Blueety/scaffold.git
cd scaffold
bash init.sh my-project-name
```

On Windows use `.\init.ps1 my-project-name`. Under the default execution policy (`Restricted`) that line fails with "running scripts is disabled"; use this instead:

```powershell
powershell -ExecutionPolicy Bypass -File .\init.ps1 my-project-name
```

The script creates `my-project-name/` in the current directory, runs `git init`, sets `core.quotepath=false`, and installs `.githooks/` as the hooks directory. There is no install step; this is not an npm package. Project names allow letters, digits, `.`, `_`, `-`, and non-ASCII characters (Chinese etc., must be valid UTF-8). Names may not be `.` / `..` / `.git` (case-insensitive), may not start with `-` or end with `.`, may not be Windows reserved device names (`CON` / `PRN` / `AUX` / `NUL` / `COM1`–`COM9` / `LPT1`–`LPT9`), and may not contain spaces, quotes, path separators, control characters, or shell metacharacters.

1. `cd my-project-name`. The skeleton commits nothing; the first commit is yours.
2. Open `AGENTS.md` in the generated project. That is the whole process, in the form the agent reads every turn.
3. Ask for a small change in a **single** file and watch it declare tier `T0` and just do it. No plan, no interruption.
4. Ask for something touching 2–3 files; it must land `tasks/<date>-<slug>/plan.md` first, with a verification command.
5. Open the `plan.md` just created under `tasks/`, delete its Goal line, and `git commit` — the hook rejects it. That is the product.

## What to say to the agent

Inside the new project, hand it the process requirement together with the task:

```
Read AGENTS.md, create the task directory per tasks/README.md, write prd.md and plan.md
first. Don't touch code yet.
Task: <one sentence>
```

`T0` (one or two files, behavior unchanged) is done directly. `T1` lands `plan.md` and dispatches the implementer without interrupting you; `T2` / `T3` wait for your plan approval and later your read of the `review.md` verdict. In between, you only spot-check two things after the fact: whether the verification commands in the plan can actually run, and whether `journal.md`'s verification results are real output or "should work".

## Three things that bite

**Your code is not in `src/`.** The gate only counts modules and files under `src/` by default. If your stack puts code in `app/`, `web/`, or `cmd/`, run the gate with `MODULE_ROOT=app`, or change the default in `scripts/check-gates.sh`. Leave it alone and the module-table comparison and size floor spin idly — the gate prints one `[!]` notice and does not block.

**Hooks die when you change machines.** `core.hooksPath` lives in `.git/config` and does not travel with a clone. After cloning elsewhere, run `git config core.hooksPath .githooks` once, or the hooks simply do not execute.

**The gate says "写法不对" (wrong format).** The machine reads only the `<!-- gate -->` header block at the top of a file, and only `- **Label**:` with an ASCII colon; a full-width colon reads as "empty". The templates are correct — copy them. If you really did write it wrong, the error prints the shape it expects.

## Updating a generated project

After the scaffold changes, you do not regenerate:

```bash
bash scripts/scaffold-update.sh ../my-project-name           # preview, writes nothing
bash scripts/scaffold-update.sh ../my-project-name --write   # write to disk (no commit)
```

It touches only paths that exist in `templates/`; `src/` and `tasks/` are never modified. `gate.conf` is classified `content`: an existing project calibration is never overwritten, and projects without one receive the template default. Verdicts, conflict sites, and every switch are in [`UPDATE.md`](UPDATE.md) (Chinese).

## Contributing

- Bugs, doc/implementation drift, or disagreements about a tradeoff: open an [issue](https://github.com/Blueety/scaffold/issues).
- To change the scaffold itself (including docs): read [`CONTRIBUTING.md`](CONTRIBUTING.md) first — what to run after a change, hard constraints, and the three CI jobs live there; the repo's hard rules are in [`AGENTS.md`](AGENTS.md).
- Pull requests are welcome; open or align on an issue first so mechanism design work is not done twice.

## Other documents

| If you want to know | Read |
|---|---|
| Why it is designed this way, key tradeoffs, boundaries (first contact) | [`INTRO.md`](INTRO.md) (Chinese) |
| Step-by-step from requirement to commit (Phase 1–4) | [`WORKFLOW.md`](WORKFLOW.md) (Chinese) |
| The generated directory tree (the only copy; `check-tree.ps1` guards it) | [`CONTRIBUTING.md` — "生成出来的项目"](CONTRIBUTING.md#生成出来的项目) (Chinese) |
| Updating a generated project: baseline, conflicts, verdicts | [`UPDATE.md`](UPDATE.md) (Chinese) |
| Changing this scaffold itself: what to run, constraints, CI | [`CONTRIBUTING.md`](CONTRIBUTING.md) / [`AGENTS.md`](AGENTS.md) (Chinese) |
| Turning a web-chat discussion (GPT / Claude / Gemini) into a task, then handing it to a local agent | [`web-chat-templates/`](web-chat-templates/README.md) (Chinese) |

## Community links

- [LINUX DO (https://linux.do/)](https://linux.do/)

## License

MIT, see [`LICENSE`](LICENSE). Generated projects are yours; no attribution required.
