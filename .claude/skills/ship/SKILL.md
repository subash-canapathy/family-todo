---
name: ship
description: Commit the current branch, push it and open a pull request using the repo PR template. Use when work is done and ready for review.
---
# /ship

1. Refuse if the current branch is `main`.
2. Run `scripts/check.sh`. If it fails, stop and fix (or report) before shipping.
3. Review `git status` and `git diff`. Make sure no secrets, `.env` files, build output or unrelated changes are staged.
4. Commit with a Conventional Commit message (`feat: …`, `fix: …`). Several focused commits are fine.
5. `git push -u origin HEAD`.
6. Write the PR body to a temp file following `.github/pull_request_template.md`: `Closes #<issue>`, a summary, the gate, how it was tested, follow-ups.
   Open the PR with the REST API (gh porcelain commands fail in cloud sessions):
   `gh api repos/{owner}/{repo}/pulls -f title="<conventional title>" -f head="$(git branch --show-current)" -f base=main -F body=@<tmpfile> --jq '.number, .html_url'`
7. **Review request.** Compare the PR author (`gh api user --jq .login`) with the repo owner (`gh api repos/{owner}/{repo} --jq .owner.login`).
   - Different: request the owner's review: `gh api -X POST repos/{owner}/{repo}/pulls/<n>/requested_reviewers -f 'reviewers[]=<owner>'`.
   - Same (Claude ran with the owner's credentials): skip the request; GitHub rejects review requests from and approvals by the PR author. Tell the user the owner merges it with admin rights once CI is green and the bot review has no unresolved blocking findings.
8. Print the PR URL. Check status later with `gh api repos/{owner}/{repo}/commits/<sha>/check-runs --jq '.check_runs[] | "\(.name) \(.conclusion)"'`. Only the owner merges.
