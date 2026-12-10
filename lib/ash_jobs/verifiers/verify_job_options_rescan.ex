defmodule AshJobs.Verifiers.VerifyJobOptionsRescan do
  @moduledoc false
  # A resource that decides its rows' job options has no scheduler on its
  # generated triggers, so it must declare the fallback itself: a scheduled
  # action whose action runs AshJobs.Rescan. Any other schedule leaves its
  # ready rows without one.
  use Spark.Dsl.Verifier

  alias Spark.Dsl.Extension
  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Verifier
  @spec verify(Spark.Dsl.t()) :: :ok
  def verify(dsl_state) do
    if job_options?(dsl_state) and not rescans?(dsl_state) do
      module = Transformer.get_persisted(dsl_state, :module)

      raise Spark.Error.DslError,
        module: module,
        message: """
        This workflow selects job_options, so the triggers generated for it have no scheduler: \
        AshOban's generated scheduler cannot ask a record for its job's options. \
        Declare the fallback in the resource's oban section, a scheduled action whose action runs AshJobs.Rescan:

            scheduled_actions do
              schedule :rescan, "* * * * *" do
                action :rescan
              end
            end

        and, in its actions:

            action :rescan, :map do
              run AshJobs.Rescan
            end

        The scheduled actions declared here are #{inspect(schedules(dsl_state))}: none of them does.
        """
    end

    :ok
  end

  defp job_options?(dsl_state) do
    not is_nil(Transformer.get_option(dsl_state, [:workflow], :job_options))
  end

  defp rescans?(dsl_state) do
    actions = List.wrap(Extension.get_entities(dsl_state, [:actions]))

    scheduled(dsl_state)
    |> Enum.any?(fn schedule ->
      # A scheduled action runs the action of its own name where it names none,
      # as AshOban resolves it.
      named = schedule.action || schedule.name

      case Enum.find(actions, &(&1.name == named)) do
        nil -> false
        action -> runs_rescan?(action.run)
      end
    end)
  end

  defp runs_rescan?({AshJobs.Rescan, _options}), do: true
  defp runs_rescan?(AshJobs.Rescan), do: true
  defp runs_rescan?(_other), do: false

  defp scheduled(dsl_state),
    do: Extension.get_entities(dsl_state, [:oban, :scheduled_actions]) || []

  defp schedules(dsl_state) do
    scheduled(dsl_state)
    |> Enum.map(&"#{&1.name} -> #{&1.action || &1.name}")
  end
end
