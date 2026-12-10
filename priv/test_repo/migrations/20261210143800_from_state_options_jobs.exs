defmodule AshJobs.TestRepo.Migrations.FromStateOptionsJobs do
  @moduledoc false
  use Ecto.Migration

  def change do
    create table(:from_state_options_jobs, primary_key: false) do
      add(:id, :uuid, primary_key: true, default: fragment("gen_random_uuid()"))
      add(:tenant_id, :uuid, null: false)
      add(:name, :text, null: false)
      add(:rank, :integer, null: false, default: 0)
      add(:scan_allowed, :boolean, null: false, default: true)
      add(:run_count, :integer, null: false, default: 0)
      add(:phase, :text, null: false, default: "waiting")
      timestamps()
    end
  end
end
