# US-JO-01 — A row's job options reach its job on every route, and the two-argument call is as before

**User-type:** developer **Status:** spec

```gherkin
Given a resource whose workflow selects a job_options module, and one that selects none
When a trigger of either is enqueued on a direct wake, by the two-argument call or with options of the caller's own
And when a ready row of the first has no job and the fallback scan reaches it
Then the first's job carries what its module decided for that row, on the direct wake and on the scan alike
And the second's job is as AshOban.run_trigger/2 inserts it
And the caller's options pass through untouched, where it gives any
And readiness decides whether a trigger runs at all, whatever options are given
```

## Acceptance criteria

- On a resource that selects no `job_options`, the two-argument
  `AshJobs.Readiness.run_trigger_if_ready/2` inserts a job whose priority,
  queue, attempts and state are those `AshOban.run_trigger/2` inserts.
- Options a caller gives reach the job untouched, and a row that is not ready
  is still not enqueued, whatever they are.
- On a resource that selects `job_options`, a job carries the module's options
  for its row when the direct wake enqueued it and when `AshJobs.Rescan`
  enqueued it; and the triggers generated for the resource have no scheduler.

## Notes

- The module is asked only when the caller gives no options: a caller that
  passes its own is obeyed as before.
