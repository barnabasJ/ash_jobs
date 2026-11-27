defmodule AshJobs.Integration.JobOptionsTest do
  @moduledoc """
  US-JO-01 and US-JO-02 — a row's job options reach its job on every route.

  Drives the real create action (whose after-action is the two-argument
  direct wake), `AshJobs.Readiness.run_trigger_if_ready/3`, and
  `AshJobs.Rescan` through its action, and asserts on persisted Oban rows — no
  mocked schedulers.
  """
  use AshJobs.DataCase, async: false
  use Oban.Testing, repo: AshJobs.TestRepo

  alias AshJobs.Readiness
  alias AshJobs.TestResources.JobOptionsJob
  alias AshJobs.TestResources.WhereGatedJob

  setup do
    TestRepo.delete_all(AshJobs.TestResources.WhereGatedNeed)
    TestRepo.delete_all(WhereGatedJob)
    TestRepo.delete_all(JobOptionsJob)
    TestRepo.delete_all(Oban.Job)
    :ok
  end

  defp manual(fun), do: Oban.Testing.with_testing_mode(:manual, fun)

  defp worker(module), do: Oban.Worker.to_string(module)

  defp enqueued(module) do
    Oban.Job
    |> where(worker: ^worker(module))
    |> where([j], j.state in ["available", "scheduled", "retryable", "executing"])
    |> TestRepo.all()
  end

  # What a job is, as Oban holds it.
  defp shape(%Oban.Job{} = job) do
    {job.priority, job.queue, job.max_attempts, job.state, job.worker}
  end

  defp rescan,
    do:
      Ash.run_action!(
        Ash.ActionInput.for_action(JobOptionsJob, :rescan, %{}, domain: AshJobs.TestDomain)
      )

  @tag story: "US-JO-01"
  test "the two-argument call is as before, the caller's options pass through, and a row's own reach its job on every route" do
    plain_worker = WhereGatedJob.AshOban.Worker.Pending

    # The old call: the create's own wake, on a resource that selects no job options.
    woken = manual(fn -> WhereGatedJob.create!(%{name: "woken", admitted: true}) end)
    assert [%Oban.Job{} = by_the_call] = enqueued(plain_worker)

    # And the job AshOban.run_trigger/2 inserts for another such row.
    by_oban =
      manual(fn ->
        quiet = WhereGatedJob.create!(%{name: "quiet", admitted: false})
        AshOban.run_trigger(WhereGatedJob.get_by_id!(quiet.id), :pending)
      end)

    assert shape(by_oban) == shape(by_the_call)

    again =
      manual(fn ->
        AshOban.run_trigger(WhereGatedJob.get_by_id!(woken.id), :pending).priority
      end)

    assert by_the_call.priority == again

    assert by_the_call.state == "available"

    # A caller's options pass through untouched; readiness still decides.
    gated = manual(fn -> WhereGatedJob.create!(%{name: "gated", admitted: false}) end)

    assert :not_ready =
             Readiness.run_trigger_if_ready(WhereGatedJob.get_by_id!(gated.id), :pending,
               priority: 3
             )

    assert length(enqueued(plain_worker)) == 2

    assert %Oban.Job{} =
             Readiness.run_trigger_if_ready(WhereGatedJob.admit!(gated), :pending, priority: 3)

    # The old call's job keeps its priority: the record selects none, so the
    # caller's options, had there been any, would have been the only other source.
    assert Enum.find(enqueued(plain_worker), &(&1.args["primary_key"]["id"] == woken.id)).priority ==
             again

    assert Enum.find(enqueued(plain_worker), &(&1.args["primary_key"]["id"] == gated.id)).priority ==
             3

    # A resource that decides its rows' job options: its generated trigger has no
    # scheduler, and the direct wake's job carries the row's own.
    options_worker = JobOptionsJob.AshOban.Worker.Pending
    refute AshOban.Info.oban_trigger(JobOptionsJob, :pending).scheduler

    ranked = manual(fn -> JobOptionsJob.create!(%{name: "ranked", rank: 7}) end)
    assert [%Oban.Job{priority: 7}] = enqueued(options_worker)

    # The job is lost, as a wake that never reached Oban loses it; the fallback
    # scan reaches the row and enqueues it with the row's own options again.
    TestRepo.delete_all(from(j in Oban.Job, where: j.worker == ^worker(options_worker)))
    assert [] = enqueued(options_worker)

    assert %{pending: %{visited: 1, enqueued: 1, failed: 0}} = rescan()

    assert [%Oban.Job{priority: 7, args: %{"primary_key" => %{"id" => id}}}] =
             enqueued(options_worker)

    assert id == ranked.id

    # A row that holds its job inserts nothing more.
    assert %{pending: %{visited: 1, enqueued: 1, failed: 0}} = rescan()
    assert length(enqueued(options_worker)) == 1
  end

  # The scheduled action as its Oban worker runs it: the schedule's job is inserted and
  # claimed from the queue, and the worker calls the action with the context AshOban
  # hands it, its private context populated.
  defp run_the_scheduled_action(resource, schedule) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      AshOban.schedule(resource, schedule)
      Oban.drain_queue(queue: :default, with_safety: false, with_recursion: false)
    end)
  end

  @tag story: "US-JO-02"
  test "the scheduled action, through its Oban worker, reaches a waiting row on a resource whose state attribute is not :state, with its context handed to it" do
    alias AshJobs.TestResources.CustomStateOptionsJob

    worker = CustomStateOptionsJob.AshOban.Worker.Waiting
    TestRepo.delete_all(CustomStateOptionsJob)

    assert AshJobs.Info.state_attribute(CustomStateOptionsJob) == :phase

    ranked =
      Oban.Testing.with_testing_mode(:manual, fn ->
        CustomStateOptionsJob.create!(%{name: "ranked", rank: 5})
      end)

    assert [%Oban.Job{priority: 5}] = enqueued(worker)

    # The job is lost, as a wake that never reached Oban loses it.
    TestRepo.delete_all(from(j in Oban.Job, where: j.worker == ^worker(worker)))
    assert [] = enqueued(worker)

    result = run_the_scheduled_action(CustomStateOptionsJob, :rescan)
    assert Map.get(result, :failure, 0) == 0
    assert Map.get(result, :discard, 0) == 0

    assert [%Oban.Job{priority: 5, args: %{"primary_key" => %{"id" => id}}}] = enqueued(worker)
    assert id == ranked.id
  end

  # The statements on the rows' table while `fun` runs, and nothing else: the
  # handler is attached for that one capture and detached as it ends, and what the
  # mailbox held before is drained and discarded.
  defp reads_while(fun) do
    parent = self()
    handler = {__MODULE__, System.unique_integer([:positive])}
    drain_mailbox()

    :telemetry.attach(
      handler,
      [:ash_jobs, :test_repo, :query],
      fn _, _, meta, _ -> send(parent, {:scan_read, meta.query, meta.params}) end,
      nil
    )

    try do
      fun.()
      send(parent, :scan_done)

      Stream.repeatedly(fn ->
        receive do
          :scan_done -> :halt
          {:scan_read, sql, params} -> {sql, params}
        after
          50 -> :halt
        end
      end)
      |> Enum.take_while(&(&1 != :halt))
      |> Enum.filter(fn {sql, _} -> String.contains?(sql, ~s("job_options_jobs")) end)
    after
      :telemetry.detach(handler)
    end
  end

  defp drain_mailbox do
    receive do
      _ -> drain_mailbox()
    after
      50 -> :ok
    end
  end

  # Whether one captured batch has a statement that names the row: a uuid reaches the
  # driver as its sixteen bytes.
  defp names?([], _id), do: false

  defp names?([{_sql, params} | rest], id) do
    {:ok, dumped} = Ecto.UUID.dump(id)
    id in params or dumped in params or names?(rest, id)
  end

  @tag story: "US-JO-04"
  test "the scan's candidates are chosen by the trigger's own where: a row it excludes costs no read",
       _ do
    worker = JobOptionsJob.AshOban.Worker.Pending
    TestRepo.delete_all(JobOptionsJob)

    {ready, blocked} =
      Oban.Testing.with_testing_mode(:manual, fn ->
        {JobOptionsJob.create!(%{name: "ready", rank: 1}),
         JobOptionsJob.create!(%{name: "blocked", rank: -1})}
      end)

    # The gate holds on the direct route: only the ready row's job was inserted.
    assert [%Oban.Job{args: %{"primary_key" => %{"id" => ready_id}}}] = enqueued(worker)
    assert ready_id == ready.id

    # The jobs are lost, as a wake that never reached Oban loses them.
    TestRepo.delete_all(from(job in Oban.Job, where: job.worker == ^worker(worker)))
    assert [] = enqueued(worker)

    # One batch, the scheduled action's alone, run as production runs it.
    batch = reads_while(fn -> run_the_scheduled_action(JobOptionsJob, :rescan) end)

    # The recovered job is the ready row's; the final check read it; no statement of
    # the scan named the excluded row: it cost no read.
    assert [%Oban.Job{args: %{"primary_key" => %{"id" => id}}}] = enqueued(worker)
    assert id == ready.id
    assert names?(batch, ready.id)
    refute names?(batch, blocked.id)
  end
end
