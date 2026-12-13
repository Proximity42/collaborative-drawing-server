defmodule CollabDraw.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  alias CollabDraw.Boards.{Board, BoardMember}

  schema "users" do
    field :email, :string
    field :password_hash, :string
    field :display_name, :string
    field :avatar_url, :string

    has_many :owned_boards, Board, foreign_key: :owner_id
    has_many :memberships, BoardMember
    has_many :boards, through: [:memberships, :board]

    timestamps(type: :utc_datetime_usec)
  end

  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :display_name, :avatar_url])
    |> update_change(:email, &String.downcase/1)
    |> validate_required([:email, :display_name])
    |> validate_format(:email, ~r/^[^\s@]+@[^\s@]+\.[^\s@]+$/)
    |> validate_length(:display_name, min: 1, max: 80)
    |> unique_constraint(:email)
  end

  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [:display_name, :avatar_url])
    |> validate_required([:display_name])
    |> validate_length(:display_name, min: 1, max: 80)
  end
end
