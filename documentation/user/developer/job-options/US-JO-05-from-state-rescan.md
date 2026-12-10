# US-JO-05 — Recover a named trigger from its matching state

**User-type:** developer **Status:** spec

```gherkin
Given a workflow with job_options and a custom state field
And two distinct automatic triggers whose from is the same waiting state
And ready, filtered-out, read-excluded and foreign-tenant rows
When the scoped rescan recovers a lost direct wake
Then each trigger matches its from state and dispatches by its original name
And only the authorized read candidates receive jobs with their row options
And repeating the scan does not add duplicate jobs
```

## Acceptance criteria

- Use `step.from || step.name` as the matching state and the declared step name as the trigger identity.
- Keep counts keyed by the declared trigger names, including distinct triggers sharing one state.
- Preserve the configured state field, read action, trigger predicate, actor, tenant, source context and job options.
- The real action regression first proves direct dispatch, removes its persisted job, and then checks fallback recovery and a repeated scan.
- Workflows without `from` retain the existing default behavior and owning tests.
