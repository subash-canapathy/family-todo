# Planning gates

Work moves through these gates in order. Each gate needs the owner's explicit approval,
recorded here in a PR that the owner opens or approves. CI (`scripts/check-gates.sh`) enforces
the order and blocks app code until implementation is approved.

Statuses: `not-started`, `in-progress`, `pending-signoff`, `approved`.

<!-- gates:begin (machine-read by scripts/check-gates.sh; keep one row per gate) -->
| Gate | Status | Approved on | Record |
|------|--------|-------------|--------|
| functionality | approved | 2026-12-07 | PLAN.md Part B |
| architecture | approved | 2026-12-18 | docs/architecture/ (ADRs 0001-0004; PLAN.md Amendments 7, 8) |
| design | approved | 2026-12-28 | docs/design/ (ADRs 0005-0010; PLAN.md Amendments 9, 10) |
| implementation | approved | 2026-12-28 | [docs/architecture/build-plan.md](architecture/build-plan.md) (PLAN.md Amendment 11) |
<!-- gates:end -->

## What each gate allows

| Current stage | Allowed changes | Output for sign-off |
|---------------|-----------------|---------------------|
| functionality | `PLAN.md`, `docs/evals/`, harness files | Amended spec, list of open questions |
| architecture  | + `docs/architecture/`, `docs/decisions/`, throwaway feasibility code in `spikes/` | Stack/architecture comparison, OAuth scopes, sharing and sync design, cost model, spike results, ADRs |
| design        | + `docs/design/` | Workflows, screens, accessibility target, conflict/recovery UX |
| implementation, before its approval | + `design/` (exported screens) | Go-ahead to build |
| implementation, once approved | app code anywhere | Increments with tests and cross-device/provider acceptance scenarios |

Rules
- Approving one gate never approves the next.
- Unresolved details in PLAN.md Part B section 9 are recorded as ADRs in `docs/decisions/`, never invented silently in code.
- `docs/evals/` (eval specs for success criteria) may change at every gate.
- `spikes/` code is evidence for a decision, not product code; it is not shipped.
