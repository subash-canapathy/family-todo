#!/usr/bin/env python3
"""Rough size of list.json for lists of different lengths (issue #75). Field layout guessed from sync-design.md."""
import json
import random

random.seed(1)
WORDS = "milk call plumber about kitchen sink before friday bring forms school birthday cake order tickets dentist".split()


def text(n):
    s = ""
    while len(s) < n:
        s += random.choice(WORDS) + " "
    return s[:n]


def new_id():
    return "%032x" % random.getrandbits(128)


def register(value):
    return {"v": value, "t": 1798441828000 + random.randrange(10**9), "o": new_id()}


def task(steps, note):
    t = {"id": new_id(), "title": register(text(45)), "by": "m1", "at": 1798441828000}
    for name, value in (("pos", "a0V"), ("done", None), ("star", False), ("due", "2027-01-06"), ("repeat", None), ("assignee", None)):
        t[name] = register(value)
    if note:
        t["note"] = register([{"insert": text(note) + "\n"}])
    if steps:
        t["steps"] = {new_id(): {"title": register(text(25)), "done": register(False), "pos": register("a0")} for _ in range(steps)}
    return t


def recent_op():
    return {"id": new_id(), "dev": new_id(), "seq": 1, "actor": "12345678901234567890", "hlc": 1798441828000,
            "kind": "set", "ent": new_id(), "f": {"title": {"v": text(45), "base": new_id()}}}


def report(name, tasks, ops):
    body = json.dumps({"tasks": tasks, "recentOps": ops}, separators=(",", ":")).encode()
    print(f"{name:52} {len(body) / 1e6:5.2f} MB")


def usual(n):
    """One task in four has 3 steps; one in three has a 100-character note."""
    return [task(random.choice([0, 0, 0, 3]), random.choice([0, 0, 100])) for _ in range(n)]


for count, ops in ((200, 300), (1000, 1000), (2000, 2000), (5000, 3000), (10000, 5000)):
    report(f"{count} usual tasks, {ops} recent changes", usual(count), [recent_op() for _ in range(ops)])
report("5000 tasks, all with 3 steps and a 300-char note", [task(3, 300) for _ in range(5000)], [recent_op() for _ in range(3000)])
report("1 task with 100 steps and a 10,000-char note", [task(100, 10000)], [])
