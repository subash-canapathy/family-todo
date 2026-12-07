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
6. Open the PR: `gh pr create --base main --title "<conventional title>" --body-file <tmpfile>` where the body follows `.github/pull_request_template.md`, includes `Closes #<issue>`, a summary, how it was tested and any screenshots or follow-ups.
7. Print the PR URL. Remind the user that CI and the Claude review bot will comment, and that only the owner can merge.
