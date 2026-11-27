defmodule AshJobs.JobOptions do
  @moduledoc """
  A resource's own say in the Oban job a trigger enqueues for one of its rows.

  Optional. A resource selects an implementation in its workflow:

      workflow do
        job_options MyApp.FulfillmentAdmission
        # ...
      end

  AshJobs asks it for the job's own Oban options whenever it enqueues one of the
  resource's triggers and the caller gave none, on a direct wake
  (`AshJobs.Readiness.run_trigger_if_ready/3`) and on the fallback
  (`AshJobs.Rescan`) alike. One function decides, whichever route enqueued the
  job.

  What it may decide is the job's: its priority, for one. Readiness never is:
  whether the trigger runs at all stays `AshJobs.Readiness`' decision.

  A resource that selects one has the cron taken off the triggers AshJobs
  generates for it. AshOban's generated scheduler enqueues with the trigger's
  static options and cannot ask a record, so its recovery would enqueue a job
  without the record's own. The resource declares a scheduled action that runs
  `AshJobs.Rescan` in their place.
  """

  @callback job_options(record :: Ash.Resource.record()) :: keyword()
end
