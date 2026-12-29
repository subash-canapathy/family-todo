# How big does a list file get? (issue #75)

- **Question:** how large is `list.json` at different numbers of tasks, and which number is still quick to sync, given that every change rewrites the file?
- **Method:** `python3 spikes/75-list-size/size.py` builds made-up lists with the fields [sync-design.md](../../docs/architecture/sync-design.md) describes
  (every field with its timestamp and change ID, plus recent changes) and prints their size as compact JSON. The layout is a guess until task 2.1b
  fixes the format. Usual tasks: 45-character titles, one in four with 3 steps, one in three with a 100-character note.
- **Result:** about 1 KB per usual task, plus about 0.3 KB per recent change.

| List | Recent changes | Size | One upload at 10 Mbit/s |
|---|---|---|---|
| 200 usual tasks | 300 | 0.3 MB | 0.2 s |
| 1,000 usual tasks | 1,000 | 1.2 MB | 1 s |
| 2,000 usual tasks | 2,000 | 2.5 MB | 2 s |
| 5,000 usual tasks | 3,000 | 5.6 MB | 4.5 s |
| 5,000 tasks, each with 3 steps and a 300-character note | 3,000 | 10.5 MB | 8 s |
| 10,000 usual tasks | 5,000 | 10.9 MB | 9 s |
| One task with 100 steps and a 10,000-character note | 0 | 0.04 MB | - |

- **Since then:** the real layout (task 2.1b) takes 2.8 MB for 2,000 usual tasks and 2,000 recent changes. A test in `packages/engine/test/limits_test.dart` keeps it under 3 MB.
- **Informs:** [ADR 0012](../../docs/decisions/0012-limits-note-format-and-speed.md). Not measured: real drives and real phones (12.5, 13.3c).
