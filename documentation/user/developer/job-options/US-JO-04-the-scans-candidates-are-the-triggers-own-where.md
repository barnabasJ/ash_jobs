# US-JO-04 — The scan's candidates are chosen by the trigger's own `where`, so a row it excludes costs no read

**User-type:** developer **Status:** spec

```gherkin
Given a resource that selects job_options, whose step declares a where
And two rows standing in that step's state, one the where admits and one it excludes, their jobs lost
When the scheduled scan runs
Then its candidates are chosen in the query by the trigger's own where, the same expression Readiness checks
And the excluded row is read by nothing: no read of the scan names it
And the admitted row is woken through Readiness, its final check, and its job carries the record's options
```

## Acceptance criteria

- The scan's read carries the trigger's generated `where`, taken from the
  trigger itself: no second copy of the predicate is written.
- A row in the phase's state that the `where` excludes is not a candidate:
  no query of the scan names it.
- Each candidate is still woken through `AshJobs.Readiness`, which checks
  it again.
- Where the expression cannot be put on the scan's read, the rows of the
  state are the candidates, as before, and Readiness still checks each.
- The capture is one batch, the scan's alone, with the statements before it
  drained and the handler detached as the capture ends; both rows are looked
  for in that batch.
