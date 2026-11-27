# US-JO-02 — The fallback, run by its Oban worker, reaches a row on a resource whose state field is not `state`

**User-type:** developer **Status:** spec

```gherkin
Given a resource that selects job_options and names a state attribute other than state
And a row of it ready, whose job a direct wake never got to insert
When the resource's scheduled action is inserted and claimed from Oban's queue, and its worker calls the action
Then the action, handed the context the worker built for it, reads the row by the configured state field
And wakes it, and its job carries the record's own options
```

## Acceptance criteria

- The schedule's job is inserted with `AshOban.schedule/2` and claimed from
  the queue with `Oban.drain_queue/2`: the action runs as its worker runs it,
  with the private context the worker hands it populated.
- The row is found by the workflow's own state field: the resource's
  `state_attribute` is not `state`.
- The job inserted for it carries what the record's `job_options/1` decided.

## Notes

- Calling `AshJobs.Readiness` directly cannot show either failure: only the
  action, run through its worker, reads the field and receives the context.
