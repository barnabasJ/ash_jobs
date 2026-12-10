# Rescan from-state repair

Task `01a26055-fa00-7ff5-bea5-9020a3ef68c1` — AshJobs Rescan fallback matches the trigger name instead of its from state, blocking publication of pin 85110c18 to GitHub main — bead `lmcp-jhp.18`.

## Reason and exact scope

The new fallback searched a declared trigger name as though it were a state. Supported `from` steps could dispatch directly but never recover a lost job after their scheduler was disabled. The repair preserves the step name and effective matching state separately. The query uses the matching state; Readiness receives the original trigger name. Counts keep their declared-name keys.

The added [rescan architecture](../rescan.md) documents the public call chain, row/trigger ownership and failure/count semantics. A real PostgreSQL regression uses a custom state field and two distinct from-state triggers, with original actor/tenant/context, configured read-action exclusion, trigger filtering, row options and repeated job uniqueness. Default matching and scheduled-worker coverage remain in existing tests.

Test setup adds only Ash's supported optional `simple_sat` dependency in the test environment. The selected 0.1.4 pin matches the verified parent lock; unrelated versions do not change. Package-local Credo configuration and an explicit alias select Credo's default checks without inheriting parent repository plugins. No checks are disabled or suppressed.

## Pinned source verification

Base: `85110c180f85db5f594647c911c8bf9453935d13` — feat(workflow): job_options, a record's say over its job, and AshJobs.Rescan as the fallback. Public main `2bb7495302c9eb4cd6d7553e687d6e348ad2e38e` is its parent.

Checked AshJobs' step DSL, `IntegrateOban` matcher construction and Readiness; Ash 3.29.1 generic-action context, preparation and supported SAT dependencies; AshOban 0.8.10 trigger APIs; and Credo 1.7.14 explicit config-file loading. The package has no installed Igniter CLI dependency; selecting its already-supported test solver does not install a runtime framework or invoke an unavailable installer.

## Review and verification outcome

Author verification passed on Elixir 1.20.1 / OTP 29: forced warnings-as-errors compilation, five focused tests, the complete suite (280 passing, three excluded) and formatting. That full run precedes a final test-only switch to `async: true`; its targeted final-head test also passes. The story-owned regression failed first on the unchanged implementation. A deterministic module-load guard fixes an existing introspection-test precondition. The new regression uses an isolated SQL sandbox owner and Oban's process-local manual mode, so it requires no singleton and runs asynchronously.

Valid default Credo 1.7.14 analysis uses installed Elixir 1.18.4 / OTP 27 because its tokenizer crashes on Elixir 1.20 sigils. Whole-package analysis remains nonzero: 158 findings versus 159 on the exact starting pin, with no new findings or findings in changed files. No check was disabled. The exact starting pin also reproduces an unrelated Elixir 1.18 DagRun compilation failure. These limits are retained rather than claimed green.

Root independent review is pending. The separate durable lane report records exact negative/positive controls, commands and baseline attribution. Publication, Makewright pin adoption and deployed consumer proof remain separate requirements. No package test alone closes the task.
