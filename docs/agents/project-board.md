# GitHub Projects workflow

Use the [DevOps Training Platform project](https://github.com/users/verf1x/projects/6). `Status` records the next step for the issue. The Priority board uses the same cards. Keep each card's `Priority` as set by the user.

## Status transitions

| Status | When to set it |
| --- | --- |
| `Backlog` | New or deferred work. Move it out when the user requests a next step or schedules it. |
| `to-wayfinder` | A large initiative needs a decision map, or an active map still has unresolved decisions. Use `wayfinder` for the map and its frontier. |
| `to-grill-with-docs` | The issue is queued for a design discussion. Use `grill-with-docs` and record decisions in the relevant issue or domain docs. |
| `to-spec` | The design discussion has resolved the questions needed to write the spec. Use `to-spec`. Keep this status while the published spec awaits approval. |
| `to-tickets` | The spec is approved and needs a breakdown. Use `to-tickets`. Keep this status through breakdown approval and publication. |
| `to-implement-spec` | Either the user approved direct implementation of a small spec or the approved tickets are published and the parent spec is ready to coordinate their delivery. Use `implement-spec`. |
| `to-implement` | An approved implementation ticket is published and has no open blockers. Use `implement`. |
| `to-pr` | Implementation and its task review are complete. Open or update the PR and link the issue. |
| `to-verify` | The PR exists. Cover its full diff against `main` with review, address findings, check applicable CI, and verify the acceptance criteria. Use `code-review` if task review did not cover the full diff. |
| `to-merge` | Review and verification are complete and the PR is ready for the user's merge decision. Merge once explicitly approved. |
| `Done` | The work is merged or a planning issue is closed after its outcome is recorded and linked to any follow-up. |

For a small spec, use `to-spec` → `to-implement-spec` once the user approves the spec and direct implementation. For a split spec, use `to-spec` → `to-tickets`, then advance the parent to `to-implement-spec` and queue each unblocked child in `to-implement`. Deferred work and children with open blockers can stay in `Backlog`. When the blockers close, queue a child only if its approved plan calls for it to proceed. When a published spec is a new issue, link it from the planning issue and continue the spec workflow on the new card.

## Updating the board

1. Read the issue, discussion, open blockers and linked PR before changing Status. Apply the [approval decisions in AGENTS.md](../../AGENTS.md#task-workflow). A column itself does not grant authorization. Keep the current stage while work or approval for its exit is pending.
2. Record the outcome and link the relevant spec, tickets, PR or verification where the next agent will find it. Update Status on the affected issue and any newly unblocked child after the transition is justified. Re-read the current Status immediately before changing it so you can account for changes made during the session.
3. With GitHub CLI Projects write access, verify the card's current Status with `gh project item-list 6 --owner verf1x --limit 500 --format json`. Match the card to the full issue URL. Run `gh project item-edit 6 --owner verf1x --url <issue-url> --field Status --value <next-status>` and read the card back. An authorized browser session can update and verify Status through the issue's Projects panel if CLI write access is unavailable.
4. If the update is blocked, report the issue link, intended Status and the reason in your handoff. Continue work within the scope already approved by the user.
