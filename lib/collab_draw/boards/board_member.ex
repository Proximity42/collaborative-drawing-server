defmodule CollabDraw.Boards.BoardMember do
  use Ecto.Schema
  import Ecto.Changeset

  alias CollabDraw.Accounts.User
  alias CollabDraw.Boards.Board

  schema "board_members" do
    field :role, Ecto.Enum, values: [:owner, :editor, :viewer], default: :viewer

    belongs_to :board, Board
    belongs_to :user, User
    belongs_to :invited_by, User, foreign_key: :invited_by_id

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(member, attrs) do
    member
    |> cast(attrs, [:board_id, :user_id, :role, :invited_by_id])
    |> validate_required([:board_id, :user_id, :role])
    |> unique_constraint([:board_id, :user_id])
  end
end
