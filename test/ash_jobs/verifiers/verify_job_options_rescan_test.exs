defmodule AshJobs.Verifiers.VerifyJobOptionsRescanTest do
  @moduledoc """
  US-JO-03 — a workflow that decides its rows' job options cannot leave the
  fallback out.

  The verifier is driven by compiling resources: one that selects job_options
  and declares no fallback, one that declares a schedule which is not the
  fallback, one that declares it, and one that selects nothing and is left as
  it was.
  """
  use ExUnit.Case, async: false

  import AshJobs.Test.CompilationHelpers

  alias AshJobs.TestResources.JobOptionsJob
  alias AshJobs.TestResources.WhereGatedJob

  defmodule Unrelated do
    @moduledoc false
    use Ash.Resource.Actions.Implementation

    @impl Ash.Resource.Actions.Implementation
    def run(_input, _opts, _context), do: {:ok, %{}}
  end

  # A resource with AshOban on it, and a domain of its own that knows it,
  # compiled from source at run time: the shared helper compiles with AshJobs
  # alone.
  defp compile_with_oban(name, dsl) do
    quoted =
      Code.string_to_quoted!("""
      defmodule #{name}Domain do
        @moduledoc false
        use Ash.Domain

        resources do
          resource #{name}
        end
      end

      defmodule #{name} do
        @moduledoc false
        use Ash.Resource,
            domain: #{name}Domain,
            extensions: [AshJobs, AshStateMachine, AshOban]

        attributes do
          uuid_primary_key :id
          attribute :state, :atom, allow_nil?: false, default: :pending
        end

        #{dsl}
      end
      """)

    Code.eval_quoted(quoted)

    {:ok, name}
  rescue
    error -> {:error, error}
  end

  defp unique(tag), do: Module.concat([__MODULE__, "#{tag}#{System.unique_integer([:positive])}"])

  defp capture_compilation(fun) do
    test_process = self()

    stderr =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        log = ExUnit.CaptureLog.capture_log(fun)
        send(test_process, {:compile_log, log})
      end)

    assert_received {:compile_log, log}
    stderr <> log
  end

  defp workflow do
    """
    workflow do
      triggers(true)
      job_options AshJobs.TestResources.JobOptionsAdmission

      step :pending do
        action :run
        on_success :completed
      end
    end

    actions do
      defaults [:read]
      update :run, do: accept([])
    end
    """
  end

  defp unrelated_schedule do
    """
    actions do
      action :other, :map do
        run AshJobs.Verifiers.VerifyJobOptionsRescanTest.Unrelated
      end
    end

    oban do
      scheduled_actions do
        schedule :other, "* * * * *" do
          action :other
        end
      end
    end
    """
  end

  defp rescan_schedule do
    """
    actions do
      action :rescan, :map do
        run AshJobs.Rescan
      end
    end

    oban do
      scheduled_actions do
        schedule :rescan, "* * * * *" do
          action :rescan
        end
      end
    end
    """
  end

  @missing ~r/selects job_options.*runs AshJobs\.Rescan/s

  @tag story: "US-JO-03"
  test "a workflow with job_options cannot leave the fallback out, and one without it is left alone" do
    # No fallback at all: the refusal names what the fallback must run.
    assert_compile_error(@missing, workflow())

    # A schedule that is not the fallback does not stand for it: the refusal is
    # reported as the module compiles, captured from the compiler's own output
    # as the shared helper captures it.
    output =
      capture_compilation(fn ->
        compile_with_oban(unique(UnrelatedOnly), workflow() <> unrelated_schedule())
      end)

    assert output =~ @missing
    assert output =~ ~r/\["other -> other"\].*none of them does/s

    # The fallback beside another schedule stands, and the trigger has no scheduler.
    name = unique(WithRescan)

    assert {:ok, _} =
             compile_with_oban(name, workflow() <> unrelated_schedule() <> rescan_schedule())

    refute AshOban.Info.oban_trigger(name, :pending).scheduler

    # The fixture declares it: no scheduler on its trigger, one schedule running the rescan.
    refute AshOban.Info.oban_trigger(JobOptionsJob, :pending).scheduler

    assert [%AshOban.Schedule{action: :rescan}] =
             AshOban.Info.oban_scheduled_actions(JobOptionsJob)

    # A workflow that selects nothing keeps its scheduler, and is asked for nothing.
    assert AshOban.Info.oban_trigger(WhereGatedJob, :pending).scheduler
    assert is_nil(AshJobs.Info.job_options(WhereGatedJob))
  end
end
