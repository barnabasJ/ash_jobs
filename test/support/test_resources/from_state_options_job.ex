defmodule AshJobs.TestResources.ObserveRescanRead do
  @moduledoc false
  use Ash.Resource.Preparation

  @impl Ash.Resource.Preparation
  @spec prepare(
          query :: Ash.Query.t(),
          opts :: keyword(),
          context :: Ash.Resource.Preparation.Context.t()
        ) :: Ash.Query.t()
  def prepare(query, _opts, context) do
    Ash.Query.before_action(query, fn prepared ->
      case prepared.context[:rescan_observer] do
        observer when is_pid(observer) ->
          send(
            observer,
            {:rescan_read, context.actor, prepared.tenant, prepared.context[:rescan_marker]}
          )

        _other ->
          :ok
      end

      prepared
    end)
  end
end

defmodule AshJobs.TestResources.FromStateOptionsJob do
  @moduledoc false
  use Ash.Resource,
    domain: AshJobs.TestDomain,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshJobs, AshStateMachine, AshOban]

  postgres do
    table "from_state_options_jobs"
    repo(AshJobs.TestRepo)
  end

  workflow do
    triggers(true)
    state_attribute :phase
    read_action :rescan_candidates
    job_options(AshJobs.TestResources.JobOptionsAdmission)

    step :waiting do
      action :resume
      on_success(:completed)
      trigger false
    end

    step :resume do
      from :waiting
      action :resume
      on_success(:completed)
      where expr(rank >= 0)
    end

    step :check do
      from :waiting
      action :check
      on_success(:completed)
      where expr(rank >= 0)
    end
  end

  oban do
    scheduled_actions do
      schedule :rescan, "* * * * *" do
        action :rescan
        queue :default
        worker_module_name AshJobs.TestResources.FromStateOptionsJob.AshOban.Worker.Rescan
      end
    end
  end

  actions do
    defaults [:read]

    create :create do
      accept [:name, :rank, :scan_allowed]
    end

    read :rescan_candidates do
      pagination do
        keyset? true
        required? false
      end

      filter expr(scan_allowed == true)
      prepare AshJobs.TestResources.ObserveRescanRead
    end

    update :resume do
      # AshJobs.Change performs imperative state/job work and has no atomic/3.
      require_atomic? false
      accept []
      change atomic_update(:run_count, expr(run_count + 1))
    end

    update :check do
      # AshJobs.Change performs imperative state/job work and has no atomic/3.
      require_atomic? false
      accept []
      change atomic_update(:run_count, expr(run_count + 1))
    end

    action :rescan, :map do
      run AshJobs.Rescan
    end
  end

  multitenancy do
    strategy :attribute
    attribute :tenant_id
  end

  attributes do
    uuid_primary_key :id
    attribute :tenant_id, :uuid, allow_nil?: false
    attribute :name, :string, allow_nil?: false, public?: true
    attribute :rank, :integer, allow_nil?: false, default: 0, public?: true
    attribute :scan_allowed, :boolean, allow_nil?: false, default: true, public?: true
    attribute :run_count, :integer, allow_nil?: false, default: 0, public?: true

    attribute :phase, :atom do
      default :waiting
      allow_nil? false
      public? true
      constraints one_of: [:waiting, :completed]
    end

    create_timestamp :inserted_at
    update_timestamp :updated_at
  end
end
