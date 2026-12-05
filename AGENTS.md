# DevOps Training Platform

When the user or this workflow names a repository skill, read `.agents/skills/<skill-name>/SKILL.md` and follow its instructions directly.

## Agent skills

- **Issue tracker.** Read the [GitHub Issues workflow](docs/agents/issue-tracker.md) before fetching, publishing, or updating tickets or specs in the tracker.
- **Project board.** Read the [GitHub Projects workflow](docs/agents/project-board.md) when picking up, advancing, or handing off a tracked task. Set its Status to the next justified stage and verify the change before handoff.
- **Triage labels.** Read the [triage role mapping](docs/agents/triage-labels.md) before filtering issues by triage status or applying a triage label.
- **Domain docs.** Read the [domain documentation guide](docs/agents/domain.md) when working on product behavior, domain terminology, or architecture decisions.

## Task workflow

Use this workflow for tasks moving from an idea to production. Resume at the current stage and reuse approvals already given for the task. Wait for the user's explicit approval at each pending decision before proceeding.

1. **Specification.** Discuss the idea with `grill-with-docs`, then write the spec with `to-spec`.

   **Decision 1.** Ask the user to approve the spec before breaking it into tickets. For a small spec that fits one implementation and verification pass, ask for approval to implement it directly with `implement-spec`.

2. **Tickets.** Use `to-tickets` to propose the breakdown, acceptance criteria, and dependencies.

   **Decision 2.** Ask the user to approve the breakdown, then publish the tickets and start implementation.

3. **Delivery.** The agent owns implementation (`implement` for tickets, `implement-spec` for the whole spec), review, the PR, CI, and verification. Read the approved scope, discussion, and linked issues. Work in dependency order, address review findings and CI failures, and verify the acceptance criteria through the affected entry points. Use `verify-<app>` for app checks and `deliver` for handoff where available. Run the relevant project checks and report any verification gaps.

   Reuse the task review from `implement` if it covered the full PR diff against `main`. Otherwise, run `code-review` against `main` before presenting the PR.

   **Decision 3.** Present the PR and verification results, then ask for approval to merge into `main`.

4. **Production.** Merge into `main` once approved. Use `retro` after the merge to capture lessons for the next task.

   **Decision 4.** Ask for approval before deploying to production. Verify the deployment outcome after it runs.
