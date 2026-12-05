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
| `to-implement` | An approved implementation ticket is published and its dependencies are satisfied. Use `implement`. |
| `to-pr` | Implementation and its task review are complete. Open the PR or finish preparing its existing draft and link the issue. |
| `to-verify` | The PR contains the complete implementation and is ready to verify. Follow the Delivery checks in AGENTS.md. |
| `to-merge` | Review and verification are complete and the PR is ready for the user's merge decision. |
| `Done` | The work is merged or a planning issue is closed after its outcome is recorded and linked to any follow-up. |

For a small spec, use `to-spec` → `to-implement-spec` once the user approves the spec and direct implementation. For a split spec, use `to-spec` → `to-tickets`, then advance the parent card to `to-implement-spec` and queue each ready child in `to-implement` after the approved tickets are published. Record that parent transition in Projects. Leave deferred or blocked children in `Backlog` until their approved plan calls for them to proceed.

For a shared integration branch, an approved dependency is satisfied once its verified change is integrated into the branch. For independent PRs, use the tracker blocker state. Keep the parent in `to-implement-spec` while building under an early draft PR. Move a child to `to-pr` once its change and task review are complete. Advance children fulfilled by the shared PR with that PR through verification and merge.

When `to-spec` publishes a separate issue, link the cards. Continue spec work on the published issue. A planning-only source can move to `Done` once it is closed with its outcome and a link to the spec. A source with remaining planning work stays at its next planning step.

## Updating the board

1. Read the issue, discussion, open blockers and linked PR before changing Status. Apply the [approval decisions in AGENTS.md](../../AGENTS.md#task-workflow). A column itself does not grant authorization. Keep the current stage while work or approval for its exit is pending.
2. Record the outcome and link the relevant spec, tickets, PR or verification where the next agent will find it. Update Status on the affected issue and any newly unblocked child after the transition is justified. Re-read the current Status immediately before changing it so you can account for changes made during the session.
3. With GitHub CLI Projects write access, verify the card's current Status with `gh project item-list 6 --owner verf1x --limit 500 --format json`. Match the card to the full issue URL. Run `gh project item-edit 6 --owner verf1x --url <issue-url> --field Status --value <next-status>` and read the card back. An authorized browser session can update and verify Status through the issue's Projects panel if CLI write access is unavailable.
4. If the update is blocked, report the issue link, intended Status and the reason in your handoff. Continue work within the scope already approved by the user.
