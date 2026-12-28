# Work ledger reports

How Family ToDo is being built by the software factory, task by task. Each report records which tasks ran in parallel and how long each took. That time is split into machine time (Claude Code threads, GitHub Actions, the review bot) and human time (Subash's answers, reviews and merges). It also has GDPval-style value metrics: expert-hours equivalent, speed, cost and first-pass acceptance.

- [`dashboard.html`](dashboard.html) is a single self-contained page. Download it and open it in a browser. It opens in light mode and has a dark mode toggle.
- The ledger is rebuilt from the project's working files every evening (Vancouver time). This folder is a copy taken at the time of each commit, so it can lag the live ledger.
- Claude time and Actions time are measured. Human hands-on time and expert-hours are estimates; the page's "Method and caveats" section explains how they are worked out.

This folder is a project record, not app code, so `scripts/check-gates.sh` allows it at every gate.
