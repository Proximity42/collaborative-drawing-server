defmodule CollabDraw.Boards do
  @moduledoc """
  Доски и доступ пользователей к ним.
  """

  import Ecto.Query

  alias CollabDraw.Accounts.User
  alias CollabDraw.Repo
  alias CollabDraw.Boards.{Board, BoardMember}

  def create_board(%User{id: user_id} = user, attrs) do
    attrs = Map.take(attrs, ["title", "description", "visibility"])

    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(
        :board,
        Board.create_changeset(%Board{owner_id: user_id}, attrs)
      )
      |> Ecto.Multi.insert(:owner_membership, fn %{board: board} ->
        BoardMember.changeset(%BoardMember{}, %{
          board_id: board.id,
          user_id: user_id,
          role: :owner
        })
      end)

    case Repo.transaction(multi) do
      {:ok, %{board: board}} ->
        {:ok, %{board | owner: user, current_user_role: :owner}}

      {:error, :board, changeset, _changes} ->
        {:error, changeset}

      {:error, :owner_membership, changeset, _changes} ->
        {:error, changeset}
    end
  end

  def list_user_boards(%User{id: user_id}) do
    query =
      from board in Board,
        join: member in BoardMember,
        on: member.board_id == board.id,
        where: member.user_id == ^user_id,
        order_by: [desc: board.updated_at],
        preload: [:owner],
        select: {board, member.role}

    query
    |> Repo.all()
    |> Enum.map(fn {board, role} -> %{board | current_user_role: role} end)
  end

  def get_board(%User{id: user_id}, board_id) do
    with {id, ""} <- Integer.parse(to_string(board_id)) do
      query =
        from board in Board,
          join: member in BoardMember,
          on: member.board_id == board.id,
          where: board.id == ^id and member.user_id == ^user_id,
          preload: [:owner],
          select: {board, member.role}

      case Repo.one(query) do
        nil -> {:error, :not_found}
        {board, role} -> {:ok, %{board | current_user_role: role}}
      end
    else
      _ -> {:error, :not_found}
    end
  end
end
