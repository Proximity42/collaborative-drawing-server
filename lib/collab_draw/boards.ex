defmodule CollabDraw.Boards do
  @moduledoc """
  Доски и доступ пользователей к ним.
  """

  import Ecto.Query

  alias CollabDraw.Accounts.User
  alias CollabDraw.Repo
  alias CollabDraw.Boards.{Board, BoardMember, BoardServer}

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
        left_join: member in BoardMember,
        on: member.board_id == board.id and member.user_id == ^user_id,
        where: not is_nil(member.id) or board.visibility == ^:public,
        order_by: [desc: board.updated_at],
        preload: [:owner],
        select: {board, member.role}

    query
    |> Repo.all()
    |> Enum.map(fn {board, role} ->
      %{board | current_user_role: role || :viewer}
    end)
  end

  def get_board(%User{id: user_id}, board_id) do
    with {id, ""} <- Integer.parse(to_string(board_id)) do
      query =
        from board in Board,
          left_join: member in BoardMember,
          on: member.board_id == board.id and member.user_id == ^user_id,
          where:
            board.id == ^id and
              (not is_nil(member.id) or board.visibility == ^:public),
          preload: [:owner],
          select: {board, member.role}

      case Repo.one(query) do
        nil -> {:error, :not_found}
        {board, role} -> {:ok, %{board | current_user_role: role || :viewer}}
      end
    else
      _ -> {:error, :not_found}
    end
  end

  def create_invite(%User{} = user, board_id) do
    with {:ok, board} <- get_board(user, board_id),
         :ok <- ensure_owner(board),
         {:ok, board} <- ensure_invite_code(board) do
      {:ok, board}
    end
  end

  def update_board(%User{} = user, board_id, attrs) do
    attrs = Map.take(attrs, ["title", "description", "visibility"])

    with {:ok, board} <- get_board(user, board_id),
         :ok <- ensure_owner(board) do
      case Repo.update(Board.update_changeset(board, attrs)) do
        {:ok, updated} ->
          {:ok,
           %{
             updated
             | owner: board.owner,
               current_user_role: board.current_user_role
           }}

        {:error, changeset} ->
          {:error, changeset}
      end
    end
  end

  def delete_board(%User{} = user, board_id) do
    with {:ok, board} <- get_board(user, board_id),
         :ok <- ensure_owner(board),
         {:ok, _board} <- Repo.delete(board) do
      BoardServer.stop(board.id)
      :ok
    end
  end

  def list_board_members(%User{} = user, board_id) do
    with {:ok, board} <- get_board(user, board_id) do
      members =
        from(member in BoardMember,
          join: user in User,
          on: user.id == member.user_id,
          where: member.board_id == ^board.id,
          select: %{
            user_id: member.user_id,
            role: member.role,
            display_name: user.display_name,
            email: user.email
          }
        )
        |> Repo.all()
        |> Enum.sort_by(fn member ->
          role_order =
            case member.role do
              :owner -> 0
              :editor -> 1
              :viewer -> 2
            end

          {role_order, to_string(member.display_name)}
        end)

      {:ok, members}
    end
  end

  def join_by_invite_code(%User{} = user, invite_code) do
    with code when is_binary(code) <- normalize_code(invite_code),
         %Board{} = board <- Repo.get_by(Board, invite_code: code) do
      case Repo.get_by(BoardMember, board_id: board.id, user_id: user.id) do
        nil ->
          case Repo.insert(
                 BoardMember.changeset(%BoardMember{}, %{
                   board_id: board.id,
                   user_id: user.id,
                   role: :editor
                 })
               ) do
            {:ok, _member} ->
              {:ok,
               board
               |> Repo.preload(:owner)
               |> Map.put(:current_user_role, :editor)}

            {:error, changeset} ->
              {:error, changeset}
          end

        member ->
          {:ok,
           board
           |> Repo.preload(:owner)
           |> Map.put(:current_user_role, member.role)}
      end
    else
      _ -> {:error, :invalid_invite}
    end
  end

  def update_member_role(%User{} = actor, board_id, member_user_id, role)
      when role in ["editor", "viewer", :editor, :viewer] do
    role_atom = if is_binary(role), do: String.to_existing_atom(role), else: role

    with {:ok, board} <- get_board(actor, board_id),
         :ok <- ensure_owner(board),
         {user_id, ""} <- Integer.parse(to_string(member_user_id)),
         %BoardMember{} = member <- Repo.get_by(BoardMember, board_id: board.id, user_id: user_id),
         :ok <- ensure_not_owner(member) do
      member
      |> BoardMember.changeset(%{role: role_atom})
      |> Repo.update()
    else
      {:error, %Ecto.Changeset{} = changeset} -> {:error, changeset}
      {:error, reason} -> {:error, reason}
      nil -> {:error, :not_found}
      _ -> {:error, :invalid_member}
    end
  end

  def update_member_role(_actor, _board_id, _member_user_id, _role),
    do: {:error, :invalid_role}

  defp ensure_owner(%Board{current_user_role: :owner}), do: :ok
  defp ensure_owner(_board), do: {:error, :forbidden}

  defp ensure_not_owner(%BoardMember{role: :owner}), do: {:error, :cannot_change_owner}
  defp ensure_not_owner(_member), do: :ok

  defp ensure_invite_code(%Board{invite_code: code} = board) when is_binary(code),
    do: {:ok, board}

  defp ensure_invite_code(%Board{} = board), do: generate_invite_code(board, 5)

  defp generate_invite_code(board, attempts) when attempts > 0 do
    code = :crypto.strong_rand_bytes(6) |> Base.url_encode64(padding: false)

    changeset =
      board
      |> Ecto.Changeset.change(invite_code: code)
      |> Ecto.Changeset.unique_constraint(:invite_code)

    case Repo.update(changeset) do
      {:ok, board} -> {:ok, board}
      {:error, _changeset} -> generate_invite_code(board, attempts - 1)
    end
  end

  defp generate_invite_code(_board, 0), do: {:error, :invite_code_unavailable}

  defp normalize_code(code) when is_binary(code) do
    code
    |> String.trim()
    |> String.split("/")
    |> List.last()
    |> to_string()
    |> String.trim()
    |> case do
      "" -> nil
      normalized -> normalized
    end
  end

  defp normalize_code(_code), do: nil
end
