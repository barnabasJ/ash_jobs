defmodule AshJobs.TestRepo.Migrations.CustomStateOptionsJobs do
  @moduledoc """
  Creates the table for the `CustomStateOptionsJob` fixture — a resource whose
  state attribute is `phase`, which decides its rows' job options.
  """
  use Ecto.Migration

  def up do
    create_if_not_exists table(:custom_state_options_jobs, primary_key: false) do
      add(:id, :uuid, primary_key: true, default: fragment("gen_random_uuid()"))
      add(:name, :text, null: false)
      add(:rank, :integer, null: false, default: 0)
      add(:run_count, :integer, null: false, default: 0)
      add(:phase, :text, null: false, default: "waiting")

      timestamps()
    end
  end

  def down do
    drop_if_exists(table(:custom_state_options_jobs))
  end
end
