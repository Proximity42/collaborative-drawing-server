defmodule CollabDrawWeb.Api.BoardController do
  use CollabDrawWeb, :controller

  alias CollabDraw.Boards
  alias CollabDrawWeb.Api.JSON

  def index(conn, _params) do
    boards = Boards.list_user_boards(conn.assigns.current_user)
    json(conn, %{data: Enum.map(boards, &JSON.board/1)})
  end

  def create(conn, params) do
    case Boards.create_board(conn.assigns.current_user, payload(params)) do
      {:ok, board} ->
        conn
        |> put_status(:created)
        |> json(%{data: JSON.board(board)})

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: JSON.errors(changeset)})
    end
  end

  def show(conn, %{"id" => id}) do
    case Boards.get_board(conn.assigns.current_user, id) do
      {:ok, board} ->
        with {:ok, board} <-
               Boards.ensure_public_membership(conn.assigns.current_user, board) do
          json(conn, %{data: JSON.board(board)})
        end

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not_found"})
    end
  end

  def update(conn, %{"id" => id} = params) do
    case Boards.update_board(
           conn.assigns.current_user,
           id,
           payload(params)
         ) do
      {:ok, board} ->
        json(conn, %{data: JSON.board(board)})

      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "forbidden"})

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not_found"})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: JSON.errors(changeset)})
    end
  end

  def delete(conn, %{"id" => id}) do
    case Boards.delete_board(conn.assigns.current_user, id) do
      :ok ->
        json(conn, %{ok: true})

      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "forbidden"})

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not_found"})

      {:error, _reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "delete_failed"})
    end
  end

  def members(conn, %{"id" => id}) do
    case Boards.list_board_members(conn.assigns.current_user, id) do
      {:ok, members} ->
        json(conn, %{data: Enum.map(members, &JSON.member/1)})

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not_found"})
    end
  end

  def invite(conn, %{"id" => id}) do
    case Boards.create_invite(conn.assigns.current_user, id) do
      {:ok, board} ->
        json(conn, %{
          invite_code: board.invite_code,
          invite_link: JSON.invite_link(board.invite_code)
        })

      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "forbidden"})

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not_found"})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: JSON.errors(changeset)})

      {:error, _reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "invite_generation_failed"})
    end
  end

  def join(conn, params) do
    invite_code =
      params["invite_code"] || params["code"] ||
        get_in(params, ["invite", "code"]) ||
        get_in(params, ["invite", "link"])

    case Boards.join_by_invite_code(conn.assigns.current_user, invite_code) do
      {:ok, board} ->
        json(conn, %{data: JSON.board(board)})

      {:error, :invalid_invite} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "invalid_invite"})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: JSON.errors(changeset)})

      {:error, _reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "join_failed"})
    end
  end

  def update_member(conn, %{"id" => id, "user_id" => user_id} = params) do
    role = params["role"] || get_in(params, ["member", "role"])

    case Boards.update_member_role(conn.assigns.current_user, id, user_id, role) do
      {:ok, member} ->
        member_data =
          case Boards.list_board_members(conn.assigns.current_user, id) do
            {:ok, members} ->
              Enum.find(members, &(&1.user_id == member.user_id)) ||
                %{
                  user_id: member.user_id,
                  role: member.role,
                  display_name: nil,
                  email: nil
                }

            {:error, _reason} ->
              %{
                user_id: member.user_id,
                role: member.role,
                display_name: nil,
                email: nil
              }
          end

        json(conn, %{data: JSON.member(member_data)})

      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "forbidden"})

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not_found"})

      {:error, :cannot_change_owner} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "cannot_change_owner"})

      {:error, :invalid_role} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "invalid_role"})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: JSON.errors(changeset)})

      {:error, _reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "member_update_failed"})
    end
  end

  defp payload(%{"board" => board}) when is_map(board), do: board
  defp payload(params) when is_map(params), do: params
end
