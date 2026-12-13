defmodule CollabDraw.Boards.BoardOperation do
  use Ecto.Schema
  import Ecto.Changeset

  alias CollabDraw.Accounts.User
  alias CollabDraw.Boards.Board

  schema "board_operations" do
    field :op_id, :string

    field :op_type, Ecto.Enum, values: [:add_object, :update_object, :delete_object, :clear_board]

    field :payload, :map, default: %{}
    field :client_id, :string

    belongs_to :board, Board
    belongs_to :actor, User, foreign_key: :actor_id

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(operation, attrs) do
    operation
    |> cast(attrs, [:board_id, :actor_id, :op_id, :op_type, :payload, :client_id])
    |> validate_required([:board_id, :op_id, :op_type])
    |> validate_length(:op_id, min: 1, max: 128)
    |> unique_constraint([:board_id, :op_id])
  end
end
