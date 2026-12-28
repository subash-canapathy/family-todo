# Work ledger reports

How Family ToDo is being built by the software factory, task by task. Each report records which tasks ran in parallel and how long each took. That time is split into machine time (Claude Code threads, GitHub Actions, the review bot) and human time (Subash's answers, reviews and merges). It also has GDPval-style value metrics: expert-hours equivalent, speed, cost and first-pass acceptance.

[![Top of the work ledger dashboard](dashboard-preview.png)](dashboard.pdf)

- [`dashboard.pdf`](dashboard.pdf) is the whole report as one long page, which GitHub can show in the browser.
- [`dashboard.html`](dashboard.html) is the interactive version, with hover details, sliders, sorting and a dark mode. GitHub shows HTML files as source, so download it and open it in a browser.
- The ledger is rebuilt from the project's working files every evening (Vancouver time), and a PR refreshes this folder on nights with new work. This folder can lag the live ledger until that PR is merged.
- Claude time and Actions time are measured. Human hands-on time and expert-hours are estimates; the "Method and caveats" section of the report explains how they are worked out.

This folder is a project record, not app code, so `scripts/check-gates.sh` allows it at every gate.
