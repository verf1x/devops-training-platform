# GitHub Issues

Issues and specs live in GitHub Issues for `verf1x/devops-training-platform`. Use `gh` for tracker operations. Add `--repo verf1x/devops-training-platform` to issue and PR commands to select this repository explicitly.

## Conventions

- **Create** with `gh issue create --title "..." --body-file <file>`. When a skill says to publish to the tracker, create a GitHub issue.
- **Read** with `gh issue view <number> --json number,title,body,labels,comments`. When a skill says to fetch a ticket, use this command.
- **List** with `gh issue list --state open --json number,title,body,labels,comments`. Add `--label` as needed and set `--limit` for the expected result count.
- **Link a sub-issue** with `gh issue create --parent <parent> ...` or `gh issue edit <parent> --add-sub-issue <child>`. On older versions of `gh`, use `gh api --method POST repos/verf1x/devops-training-platform/issues/<parent>/sub_issues -F sub_issue_id=<child-db-id>`. If sub-issues are unavailable, add `Part of #<parent>` to the child body.
- **Add blockers** with `gh issue create --blocked-by <n>,<n> ...` or `gh issue edit <child> --add-blocked-by <blocker>`. On older versions of `gh`, use `gh api --method POST repos/verf1x/devops-training-platform/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`. Get a numeric database ID with `gh api repos/verf1x/devops-training-platform/issues/<n> --jq '.id'`. If native dependencies are unavailable, add a `Blocked by: #<n>, #<n>` line to the issue body.
- **Find open blockers** with `gh api --paginate repos/verf1x/devops-training-platform/issues/<n>/dependencies/blocked_by --jq '.[] | select(.state == "open") | .number'`. For blockers recorded on the `Blocked by:` line, read each referenced issue's state with `gh issue view <number> --json state`. An issue is unblocked when every blocker has closed.
- **Comment** with `gh issue comment <number> --body-file <file>`.
- **Apply or remove labels** with `gh issue edit <number> --add-label "..." --remove-label "..."`. Use the mapping in `triage-labels.md`.
- **Close** by posting the explanation with `gh issue comment` and then running `gh issue close <number>`.

## Pull requests as a triage surface

**PRs as a request surface: no.** _Set to `yes` if this repo treats external PRs as feature requests._

When enabled, use the same triage labels and states for issues and PRs.

- Read a PR with `gh pr view <number> --json number,title,body,labels,comments` and `gh pr diff <number>`.
- List external PRs with `gh api --paginate 'repos/verf1x/devops-training-platform/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, author_association, labels: [.labels[].name]}'`.
- Use `gh pr comment`, `gh pr edit`, and `gh pr close` to update a PR.
- Resolve a bare `#number` with `gh pr view <number>` and fall back to `gh issue view <number>`.

## Wayfinding operations

Check for the `wayfinder:*` labels needed for the current map with `gh label list`. Create missing labels with `gh label create <label>` using the same `--repo` option.

- **Map** Create one issue with `gh issue create --label wayfinder:map ...`. Its body holds Notes, Decisions-so-far, and Fog.
- **Child ticket** Link it as a sub-issue and apply `wayfinder:<type>` (`research`, `prototype`, `grilling`, or `task`). If sub-issues are unavailable, add the child to a task list in the map body and add `Part of #<map>` to the child.
- **Frontier** Read the map's children in order with `gh api --paginate repos/verf1x/devops-training-platform/issues/<map>/sub_issues` or use its task list. Pick the first open, unassigned child with no open blockers.
- **Claim** Assign the ticket to yourself with `gh issue edit <number> --add-assignee @me` before starting work.
- **Resolve** Post the answer to the ticket, close it, and add a summary and link to the map's Decisions-so-far.
