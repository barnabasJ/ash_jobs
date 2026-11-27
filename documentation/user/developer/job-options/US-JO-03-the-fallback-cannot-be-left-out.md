# US-JO-03 — A workflow that decides its rows' job options cannot leave the fallback out

**User-type:** developer **Status:** spec

```gherkin
Given a workflow that selects job_options, whose generated triggers therefore have no scheduler
When the resource declares no scheduled action, or one whose action is not AshJobs.Rescan
Then it does not compile, the error naming what is missing and the schedules it found
And when it declares a scheduled action whose action runs AshJobs.Rescan, it compiles and its trigger has no scheduler
And a workflow that selects nothing is not asked for one, and keeps its scheduler
```

## Acceptance criteria

- A resource selecting `job_options` with no scheduled action fails to
  compile with a message naming `AshJobs.Rescan` as what the fallback must run.
- A resource selecting `job_options` whose only scheduled action runs
  something else fails to compile, the message listing that schedule by name
  and action: an unrelated schedule does not stand for the fallback.
- The same resource with a scheduled action running `AshJobs.Rescan`, beside
  another schedule, compiles; its generated trigger has no scheduler.
- The fixture that declares it has no scheduler on its trigger and one
  schedule running the rescan.
- A resource that selects nothing keeps the scheduler on its generated
  triggers, and `AshJobs.Info.job_options/1` is nil for it.

## Notes

- The check is on what a scheduled action's action runs, not on how many
  schedules the resource declares.
