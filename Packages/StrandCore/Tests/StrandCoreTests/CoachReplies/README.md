# Test material for the coach's figure check

`evidence-a` to `evidence-h`: what the coach's own tools answered for eight invented people, written once by
`CoachEvidenceDumpTests` (NoopCoreJNI, with `COACH_EVIDENCE_OUT` set) and frozen here. `## context` is the context block,
`## tool <name>` one tool result. Three things were changed by hand: sleep efficiency (the tool prints a stored fraction as
"1%"), and added context lines for memory, plan and the weight trend in the exact form the engine writes them. "Today" is
Saturday, 26 December 2026. No real person's data.

`replies-*.txt`: replies as a coach could write them.

    === <language> <person> ok|bad
    ? what the wearer wrote (one line; may be empty)
    the reply, any number of lines

`[[61 ms|value]]` marks an invented figure in a `bad` reply. Everything unmarked must not be flagged. The word after the
bar says what is wrong: `value` (stands nowhere), `day` (true for another day), `measure` (true for another measure),
`compare` (difference or percentage that does not follow), `date`, `time`, `mean` (a sum or average that does not follow).

- `replies-own.txt`: by the author of the checker, before the checker existed.
- `replies-unseen-1.txt`: by an author who saw neither the checker nor `replies-own.txt`; the checker learned from it.
- `replies-unseen-2.txt`: by an author who saw none of the other files; the first run on it was a fair measure, then the checker learned from it.
- `replies-unseen-3.txt`: the same way by another author. Its first run is the published number; a few general lessons were taken
  from it afterwards, so later runs are no fair measure.
