# Стандартные bigint id (проект создан без --binary-id).
defmodule CollabDraw.Repo.Migrations.CreateCoreTables do
  use Ecto.Migration

  def change do
    create table(:users) do
      add :email, :string, null: false
      add :password_hash, :string, null: false
      add :display_name, :string, null: false
      add :avatar_url, :string

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:users, [:email])

    create constraint(:users, :email_must_be_lowercase, check: "email = lower(email)")

    create table(:boards) do
      add :owner_id, references(:users, on_delete: :delete_all), null: false
      add :title, :string, null: false
      add :description, :text
      add :visibility, :string, null: false, default: "private"
      add :invite_code, :string
      add :preview_url, :string
      add :version, :integer, null: false, default: 1

      timestamps(type: :utc_datetime_usec)
    end

    create index(:boards, [:owner_id])

    create unique_index(:boards, [:invite_code], where: "invite_code IS NOT NULL")

    create constraint(:boards, :visibility_must_be_valid,
             check: "visibility IN ('private', 'public')"
           )

    create constraint(:boards, :version_must_be_positive, check: "version > 0")

    create table(:board_members) do
      add :board_id, references(:boards, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :role, :string, null: false, default: "viewer"
      add :invited_by_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime_usec)
    end

    create index(:board_members, [:board_id])
    create index(:board_members, [:user_id])
    create unique_index(:board_members, [:board_id, :user_id])

    create constraint(:board_members, :role_must_be_valid,
             check: "role IN ('owner', 'editor', 'viewer')"
           )

    create table(:board_objects) do
      add :board_id, references(:boards, on_delete: :delete_all), null: false

      # ID объекта генерирует клиент — это нужно для оффлайна и
      # идемпотентной синхронизации.
      add :object_id, :string, null: false

      add :kind, :string, null: false
      add :payload, :map, null: false, default: fragment("'{}'::jsonb")
      add :z_index, :integer, null: false, default: 0
      add :version, :integer, null: false, default: 1

      add :created_by_id, references(:users, on_delete: :nilify_all)
      add :updated_by_id, references(:users, on_delete: :nilify_all)

      add :deleted_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create index(:board_objects, [:board_id])
    create index(:board_objects, [:board_id, :updated_at])
    create unique_index(:board_objects, [:board_id, :object_id])

    create constraint(:board_objects, :version_must_be_positive, check: "version > 0")

    create constraint(:board_objects, :kind_must_not_be_empty, check: "length(kind) > 0")

    create table(:board_operations) do
      add :board_id, references(:boards, on_delete: :delete_all), null: false
      add :actor_id, references(:users, on_delete: :nilify_all)

      # op_id генерирует клиент. Уникальность в рамках доски
      # защищает от повторной отправки одной и той же операции.
      add :op_id, :string, null: false

      add :op_type, :string, null: false
      add :payload, :map, null: false, default: fragment("'{}'::jsonb")
      add :client_id, :string

      timestamps(type: :utc_datetime_usec)
    end

    create index(:board_operations, [:board_id, :id])
    create index(:board_operations, [:board_id, :inserted_at])
    create unique_index(:board_operations, [:board_id, :op_id])

    create constraint(:board_operations, :op_type_must_be_valid,
             check: "op_type IN ('add_object', 'update_object', 'delete_object', 'clear_board')"
           )

    create table(:board_snapshots) do
      add :board_id, references(:boards, on_delete: :delete_all), null: false

      # Последняя операция, вошедшая в снапшот.
      add :last_operation_id, :bigint

      add :format_version, :integer, null: false, default: 1
      add :state, :map, null: false, default: fragment("'{}'::jsonb")
      add :object_count, :integer, null: false, default: 0
      add :automatic, :boolean, null: false, default: true

      add :created_by_id, references(:users, on_delete: :nilify_all)

      timestamps(type: :utc_datetime_usec)
    end

    create index(:board_snapshots, [:board_id, :inserted_at])

    create unique_index(:board_snapshots, [:board_id, :last_operation_id],
             where: "last_operation_id IS NOT NULL"
           )

    create constraint(:board_snapshots, :object_count_must_be_non_negative,
             check: "object_count >= 0"
           )
  end
end
