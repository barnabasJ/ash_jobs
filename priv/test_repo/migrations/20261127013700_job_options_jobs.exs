defmodule AshJobs.TestRepo.Migrations.JobOptionsJobs do
  @moduledoc """
  Creates the table for the `JobOptionsJob` fixture — the resource whose
  workflow selects `job_options`, so each row's trigger job carries the row's
  own priority and the generated triggers have no scheduler.
  """
  use Ecto.Migration

  def up do
    create_if_not_exists table(:job_options_jobs, primary_key: false) do
      add(:id, :uuid, primary_key: true, default: fragment("gen_random_uuid()"))
      add(:name, :text, null: false)
      add(:rank, :integer, null: false, default: 0)
      add(:run_count, :integer, null: false, default: 0)
      add(:state, :text, null: false, default: "pending")

      timestamps()
    end
  end

  def down do
    drop_if_exists(table(:job_options_jobs))
  end
end
