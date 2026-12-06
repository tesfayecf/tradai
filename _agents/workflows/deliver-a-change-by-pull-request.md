# Workflow: deliver a change by pull request

1. Branch from `master`: `git switch master && git pull --ff-only`, then
   `git switch -c <type>/<short-description>` (`feat`, `fix`, `refactor`, `docs`, `chore`, `test`).
2. Make the change. Record significant decisions ([workflow](add-a-decision-record.md)) and update
   the `_agents/` files, `ARCHITECTURE.md` and `README.md` the change makes outdated.
3. Run the [quality gate](run-the-quality-gate.md) until green.
4. Commit in conventional style: `<type>(<scope>): <summary>`, with scope `app`, `android`,
   `pipeline`, `catalog` or `agents` where it helps.
5. Open the pull request against `master` with a summary, screenshots for UI changes, the impact
   and the validation you ran (including model tests and whether it ran on a phone).
6. Leave the merge to the owner.
