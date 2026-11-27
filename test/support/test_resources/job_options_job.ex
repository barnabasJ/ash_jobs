defmodule AshJobs.TestResources.JobOptionsAdmission do
  @moduledoc false
  # The fixture's say in each row's job: its rank is the job's priority.
  @behaviour AshJobs.JobOptions

  @impl AshJobs.JobOptions
  def job_options(%{rank: rank}), do: [priority: rank]
end

defmodule AshJobs.TestResources.JobOptionsJob do
  @moduledoc false
  use Ash.Resource,
    domain: AshJobs.TestDomain,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshJobs, AshStateMachine, AshOban]

  postgres do
    table "job_options_jobs"
    repo(AshJobs.TestRepo)
  end

  workflow do
    triggers(true)
    job_options(AshJobs.TestResources.JobOptionsAdmission)

    step :pending do
      action(:run)
      on_success(:completed)
      # The trigger's own gate: a row of negative rank stands in the phase's state
      # without being a candidate for its job.
      where(expr(rank >= 0))
    end
  end

  oban do
    # The fallback for a job a direct wake never inserted: the triggers
    # generated for this resource have no scheduler of their own.
    scheduled_actions do
      schedule :rescan, "* * * * *" do
        action(:rescan)
        queue(:default)
        worker_module_name(AshJobs.TestResources.JobOptionsJob.AshOban.Worker.Rescan)
      end
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:rank, :integer, allow_nil?: false, default: 0, public?: true)
    attribute(:run_count, :integer, default: 0, allow_nil?: false, public?: true)

    attribute(:state, :atom) do
      default(:pending)
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:pending, :completed])
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    defaults([:read])

    create :create do
      accept([:name, :rank])
    end

    update :run do
      require_atomic?(false)
      accept([])
      change(atomic_update(:run_count, expr(run_count + 1)))
    end

    action :rescan, :map do
      run(AshJobs.Rescan)
    end
  end

  code_interface do
    define(:create)
    define(:get_by_id, action: :read, get_by: [:id])
  end
end
