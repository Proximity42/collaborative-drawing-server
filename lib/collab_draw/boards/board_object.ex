defmodule CollabDraw.Boards.BoardObject do
  use Ecto.Schema
  import Ecto.Changeset

  alias CollabDraw.Accounts.User
  alias CollabDraw.Boards.Board

  schema "board_objects" do
    field :object_id, :string
    field :kind, :string
    field :payload, :map, default: %{}
    field :z_index, :integer, default: 0
    field :version, :integer, default: 1
    field :deleted_at, :utc_datetime_usec

    belongs_to :board, Board
    belongs_to :created_by, User, foreign_key: :created_by_id
    belongs_to :updated_by, User, foreign_key: :updated_by_id

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(object, attrs) do
    object
    |> cast(attrs, [
      :board_id,
      :object_id,
      :kind,
      :payload,
      :z_index,
      :version,
      :created_by_id,
      :updated_by_id,
      :deleted_at
    ])
    |> validate_required([:board_id, :object_id, :kind])
    |> validate_length(:object_id, min: 1, max: 128)
    |> unique_constraint([:board_id, :object_id])
  end
end
