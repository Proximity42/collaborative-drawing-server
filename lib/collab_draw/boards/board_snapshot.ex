defmodule CollabDraw.Boards.BoardSnapshot do
  use Ecto.Schema
  import Ecto.Changeset

  alias CollabDraw.Accounts.User
  alias CollabDraw.Boards.Board

  schema "board_snapshots" do
    field :last_operation_id, :integer
    field :format_version, :integer, default: 1
    field :state, :map, default: %{}
    field :object_count, :integer, default: 0
    field :automatic, :boolean, default: true

    belongs_to :board, Board
    belongs_to :created_by, User, foreign_key: :created_by_id

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(snapshot, attrs) do
    snapshot
    |> cast(attrs, [
      :board_id,
      :last_operation_id,
      :format_version,
      :state,
      :object_count,
      :automatic,
      :created_by_id
    ])
    |> validate_required([:board_id, :state])
    |> validate_number(:object_count, greater_than_or_equal_to: 0)
  end
end
