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
        json(conn, %{data: JSON.board(board)})

      {:error, :not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not_found"})
    end
  end

  defp payload(%{"board" => board}) when is_map(board), do: board
  defp payload(params) when is_map(params), do: params
end
