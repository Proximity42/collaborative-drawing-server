defmodule CollabDraw.Boards.Board do
  use Ecto.Schema
  import Ecto.Changeset

  alias CollabDraw.Accounts.User
  alias CollabDraw.Boards.{BoardMember, BoardObject, BoardOperation, BoardSnapshot}

  schema "boards" do
    field :title, :string
    field :description, :string
    field :visibility, Ecto.Enum, values: [:private, :public], default: :private
    field :invite_code, :string
    field :preview_url, :string
    field :version, :integer, default: 1

    field :current_user_role, Ecto.Enum,
      values: [:owner, :editor, :viewer],
      virtual: true

    belongs_to :owner, User
    has_many :members, BoardMember
    has_many :objects, BoardObject
    has_many :operations, BoardOperation
    has_many :snapshots, BoardSnapshot

    timestamps(type: :utc_datetime_usec)
  end

  def create_changeset(board, attrs) do
    board
    |> cast(attrs, [
      :owner_id,
      :title,
      :description,
      :visibility,
      :invite_code,
      :preview_url
    ])
    |> validate_required([:owner_id, :title])
    |> validate_length(:title, min: 1, max: 120)
    |> unique_constraint(:invite_code)
  end

  def update_changeset(board, attrs) do
    board
    |> cast(attrs, [:title, :description, :visibility, :invite_code, :preview_url])
    |> validate_required([:title])
    |> validate_length(:title, min: 1, max: 120)
    |> unique_constraint(:invite_code)
    |> optimistic_lock(:version)
  end
end
