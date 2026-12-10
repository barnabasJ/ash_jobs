defmodule AshJobs.Rescan do
  @moduledoc """
  The scheduled action that is the fallback for a trigger's job a direct wake
  never inserted, on a resource with job options.

  Every trigger's job is enqueued by the direct wake that found the row ready. A
  wake that never reached Oban leaves a ready row without a job. This action,
  which the resource schedules itself, visits every row standing in a state a
  trigger is generated for and wakes each through
  `AshJobs.Readiness.run_trigger_if_ready/3`, giving no options of its own: the
  record's `c:AshJobs.JobOptions.job_options/1` decides, as on the direct wake.
  Whether a row is ready stays Readiness' decision, and a row that already holds
  its job inserts nothing.

  Its candidates are chosen by the trigger's own `where`, in the query; each is then
  woken through Readiness, which checks it again.

  It runs as the scheduled action's Oban worker hands it to run: with the actor,
  the tenant, the authorization and the domain of the context Ash built for it.
  It reads rows by the workflow's own state field, whichever it is named.
  A step matches `from || name`; dispatch and result keys retain its declared name.

  Architecture: [fallback recovery](../../documentation/architecture/rescan.md).
  """

  use Ash.Resource.Actions.Implementation

  alias Ash.Resource.Actions.Implementation.Context
  alias AshJobs.Readiness

  @page_size 500

  @impl Ash.Resource.Actions.Implementation
  @spec run(input :: Ash.ActionInput.t(), opts :: keyword(), context :: Context.t()) ::
          {:ok, map()} | {:error, term()}
  def run(input, _opts, context) do
    resource = input.resource

    {:ok, Map.new(steps(resource), fn step -> {step.name, rescan(resource, step, context)} end)}
  end

  # The regular steps with generated triggers, retaining both matching state
  # and trigger identity. Manual steps and error handlers are excluded.
  defp steps(resource) do
    resource
    |> AshJobs.Info.regular_steps()
    |> Enum.reject(fn step ->
      step.trigger == false or (is_nil(step.on_success) and not is_nil(step.on_complete))
    end)
  end

  defp rescan(resource, step, context) do
    state = step.from || step.name

    query =
      resource
      |> Ash.Query.for_read(read_action(resource), %{},
        domain: context.domain,
        actor: context.actor,
        tenant: context.tenant,
        authorize?: context.authorize?
      )
      # With the context the action was handed: what authorized the action, as the
      # Oban worker's own context does, carries to the rows it reads.
      |> Ash.Query.set_context(context.source_context || %{})
      # Built at run time, on the field the workflow names: the function, not the
      # macro, which reads a keyword list as an expression.
      |> Ash.Query.do_filter([{AshJobs.Info.state_attribute(resource), state}])
      # In the order of the primary keys, so that the jobs of one pass reach Oban in
      # an order a rerun of the pass repeats.
      |> Ash.Query.sort(Ash.Resource.Info.primary_key(resource))
      |> candidates(AshOban.Info.oban_trigger(resource, step.name))

    answers = Enum.map(rows(resource, query), &wake(&1, step.name))

    %{
      visited: length(answers),
      enqueued: Enum.count(answers, &(&1 == :enqueued)),
      failed: Enum.count(answers, &(&1 == :failed))
    }
  end

  # The trigger's own `where`, put on the scan's read: the expression Readiness
  # checks each candidate against, so a row it excludes is never a candidate and
  # costs no read. Readiness stays the final check on each candidate. No second copy
  # of a predicate is written here.
  defp candidates(query, trigger) do
    case Ash.Query.do_filter(query, trigger.where) do
      %{errors: []} = filtered -> filtered
      _filtered -> query
    end
  end

  # A row at a time, in pages, where the read supports keyset pagination; all at
  # once where it does not.
  defp rows(resource, query) do
    action = Ash.Resource.Info.action(resource, read_action(resource))

    if action.pagination && action.pagination.keyset? do
      Ash.stream!(query, batch_size: @page_size)
    else
      Ash.read!(query)
    end
  end

  # One row's outcome, its own: a row that cannot be woken is counted and the
  # pass goes on.
  defp wake(row, trigger_name) do
    case Readiness.run_trigger_if_ready(row, trigger_name) do
      %Oban.Job{} -> :enqueued
      result when result in [:not_ready, :terminal] -> :kept
      {:error, _reason} -> :failed
    end
  rescue
    _error -> :failed
  end

  # The read the workflow names for scanning across tenants; the primary read
  # where it names none.
  defp read_action(resource) do
    AshJobs.Info.read_action(resource) ||
      Ash.Resource.Info.primary_action!(resource, :read).name
  end
end
