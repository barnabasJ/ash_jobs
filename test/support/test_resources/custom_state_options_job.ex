defmodule AshJobs.TestResources.CustomStateOptionsJob do
  @moduledoc false
  # A resource whose state attribute is not `state`, and which decides its rows'
  # job options: the fallback scan must read the configured field and must run
  # as the Oban worker hands it its context.
  use Ash.Resource,
    domain: AshJobs.TestDomain,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshJobs, AshStateMachine, AshOban]

  postgres do
    table "custom_state_options_jobs"
    repo(AshJobs.TestRepo)
  end

  workflow do
    triggers(true)
    state_attribute(:phase)
    job_options(AshJobs.TestResources.JobOptionsAdmission)

    step :waiting do
      action(:run)
      on_success(:completed)
    end
  end

  oban do
    scheduled_actions do
      schedule :rescan, "* * * * *" do
        action(:rescan)
        queue(:default)
        worker_module_name(AshJobs.TestResources.CustomStateOptionsJob.AshOban.Worker.Rescan)
      end
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:rank, :integer, allow_nil?: false, default: 0, public?: true)
    attribute(:run_count, :integer, default: 0, allow_nil?: false, public?: true)

    attribute(:phase, :atom) do
      default(:waiting)
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:waiting, :completed])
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
