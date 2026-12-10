# job options — developer documentation

A resource may decide the Oban job each of its rows is enqueued with: the job's
priority, for one. It selects a module implementing `AshJobs.JobOptions` in its
workflow, and AshJobs asks that module wherever it enqueues one of the
resource's triggers and the caller gave no options of its own — on a direct wake
and on the fallback scan alike, so one function decides, whichever route
enqueued the job.

AshOban's generated scheduler cannot ask a record: it enqueues with the
trigger's static options. So the triggers AshJobs generates for such a resource
have no scheduler, and the resource schedules `AshJobs.Rescan` itself, which
wakes each row through the same readiness path.

## Stories

| ID       | Story                                                                                              | File                                                                      |
| -------- | -------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| US-JO-01 | A row's job options reach its job on every route; the two-argument call is as before               | [US-JO-01](./US-JO-01-job-options-on-every-route.md)                      |
| US-JO-02 | The fallback, run by its Oban worker, reaches a row on a resource whose state field is not `state` | [US-JO-02](./US-JO-02-the-scheduled-action-as-its-worker-runs-it.md)      |
| US-JO-03 | A workflow that decides its rows' job options cannot leave the fallback out                        | [US-JO-03](./US-JO-03-the-fallback-cannot-be-left-out.md)                 |
| US-JO-04 | The scan's candidates are chosen by the trigger's own `where`, so a row it excludes costs no read  | [US-JO-04](./US-JO-04-the-scans-candidates-are-the-triggers-own-where.md) |
| US-JO-05 | A named trigger recovers from its matching state with its scoped read and row options | [US-JO-05](./US-JO-05-from-state-rescan.md) |

Architecture and the public call chain: [fallback recovery](../../../architecture/rescan.md).
