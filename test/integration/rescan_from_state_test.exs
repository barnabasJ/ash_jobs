defmodule AshJobs.Integration.RescanFromStateTest do
  @moduledoc "US-JO-05 — the rescan matches from-state and wakes each declared trigger."
  use AshJobs.DataCase, async: false

  alias AshJobs.Readiness
  alias AshJobs.TestResources.FromStateOptionsJob

  defp create(name, rank, tenant, opts \\ []) do
    FromStateOptionsJob
    |> Ash.Changeset.for_create(
      :create,
      %{name: name, rank: rank, scan_allowed: Keyword.get(opts, :scan_allowed, true)},
      domain: AshJobs.TestDomain,
      tenant: tenant
    )
    |> Ash.create!()
  end

  defp jobs(worker) do
    worker = Oban.Worker.to_string(worker)
    Oban.Job |> where(worker: ^worker) |> TestRepo.all()
  end

  @tag story: "US-JO-05"
  test "from-state recovery preserves both trigger identities and the scoped read contract" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      tenant = Ash.UUID.generate()
      other_tenant = Ash.UUID.generate()
      actor = %{id: "rescan-actor"}
      primary = FromStateOptionsJob.AshOban.Worker.Resume
      secondary = FromStateOptionsJob.AshOban.Worker.Check
      ready = create("ready", 6, tenant)
      _excluded_where = create("excluded by where", -1, tenant)
      _excluded_read = create("excluded by read action", 7, tenant, scan_allowed: false)
      _foreign = create("other tenant", 8, other_tenant)

      assert ready.phase == :waiting
      assert AshJobs.Info.state_attribute(FromStateOptionsJob) == :phase
      assert AshJobs.Info.read_action(FromStateOptionsJob) == :rescan_candidates
      assert [] == jobs(primary)
      assert [] == jobs(secondary)
      refute AshOban.Info.oban_trigger(FromStateOptionsJob, :resume).scheduler
      refute AshOban.Info.oban_trigger(FromStateOptionsJob, :check).scheduler

      assert %Oban.Job{priority: 6} = Readiness.run_trigger_if_ready(ready, :resume)
      assert [%Oban.Job{priority: 6}] = jobs(primary)

      TestRepo.delete_all(
        from(job in Oban.Job, where: job.worker == ^Oban.Worker.to_string(primary))
      )

      assert [] == jobs(primary)

      input =
        Ash.ActionInput.for_action(FromStateOptionsJob, :rescan, %{},
          domain: AshJobs.TestDomain,
          actor: actor,
          tenant: tenant,
          context: %{rescan_observer: self(), rescan_marker: :preserved}
        )

      assert %{
               resume: %{visited: 1, enqueued: 1, failed: 0},
               check: %{visited: 1, enqueued: 1, failed: 0}
             } = Ash.run_action!(input)

      assert_receive {:rescan_read, ^actor, ^tenant, :preserved}
      assert_receive {:rescan_read, ^actor, ^tenant, :preserved}
      assert [%Oban.Job{priority: 6, args: %{"primary_key" => %{"id" => id}}}] = jobs(primary)
      assert id == ready.id
      assert [%Oban.Job{priority: 6, args: %{"primary_key" => %{"id" => id}}}] = jobs(secondary)
      assert id == ready.id

      assert %{
               resume: %{visited: 1, enqueued: 1, failed: 0},
               check: %{visited: 1, enqueued: 1, failed: 0}
             } = Ash.run_action!(input)

      assert [_one] = jobs(primary)
      assert [_one] = jobs(secondary)
    end)
  end
end
