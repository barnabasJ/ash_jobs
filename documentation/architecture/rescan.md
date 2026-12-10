# Row-owned job options and fallback recovery

A workflow can select `AshJobs.JobOptions`. The direct wake and fallback use its row options through `AshJobs.Readiness.run_trigger_if_ready/3`. The library disables the automatic regular-step schedulers for this mode, so the resource declares a scheduled action implemented by `AshJobs.Rescan`.

## Trigger identity and matching state

A regular step has a declared name and an effective matching state, `step.from || step.name`. They are different when the author uses `from`. The configured `state_attribute` holds the matching state. The declared name identifies the generated AshOban trigger. Distinct triggers may match the same state and retain independent predicates, jobs and result counters.

Rescan selects automatic regular steps and excludes manual/error-handler steps as before. It queries each step's matching state and generated trigger predicate, then wakes each candidate with the declared trigger name. Result keys remain those names. `visited` counts candidates; `enqueued` counts successful wake results returning an Oban job, including an existing unique job; `failed` counts failed wakes. Repeating a wake does not imply a newly inserted job.

## Public behavior chain

- A resource's authored scheduled action calls `AshJobs.Rescan.run/3` through `Ash.ActionInput.for_action/4` and `Ash.run_action!/1`. AshOban can invoke that action through its generated scheduled worker. The package scheduled-worker test enters through `AshOban.schedule/2` and `Oban.drain_queue/2`.
- `AshJobs.Rescan.run/3` selects steps through `AshJobs.Info.regular_steps/1` and the read action through `AshJobs.Info.read_action/1` or `Ash.Resource.Info.primary_action!/2`. It supplies the action's actor, tenant, authorization, domain and source context to the read.
- The selected resource read uses `Ash.Query.for_read/4`, the configured state attribute and the generated `AshOban.Info.oban_trigger/2` predicate. Keyset-capable reads use `Ash.stream!/2`; other reads use `Ash.read!/1`.
- Each candidate calls `AshJobs.Readiness.run_trigger_if_ready/3` with the original trigger name. Readiness rechecks readiness and that trigger's current predicate. When ready, it selects caller or row options and calls `AshOban.run_trigger/3`.
- A query failure fails the action. An individual wake failure is counted and does not stop other candidates. Rows that are terminal or not ready do not enqueue a new job. Existing Oban uniqueness preserves the no-duplicate-job behavior.

No new policy bypass, caller-owned credential path, workflow-specific engine choice or alternate data store is introduced. Existing default step-name matching, scheduled worker context, custom state fields and job-option behavior retain their owning tests.

## Checked dependency contract

The package lock pins Ash 3.29.1 and AshOban 0.8.10. Their source confirms the generic action context fields and public trigger/read entry points used here. The selected test-only `simple_sat` 0.1.4 supplies Ash's supported optional SAT solver for policy test fixtures. It does not change consumer runtime dependencies.

The `US-JO-05` real database regression covers two from-state triggers on one custom state field, direct versus fallback dispatch, read-action and trigger exclusions, tenant isolation, actor/source context and repeated job uniqueness. `US-JO-01` through `US-JO-04` retain default behavior and scheduled-worker coverage. Package test success does not prove consumer adoption or deployment.
