defmodule CollabDrawWeb.BoardChannel do
  use CollabDrawWeb, :channel

  alias CollabDraw.Accounts.User
  alias CollabDraw.Boards
  alias CollabDraw.Boards.BoardServer
  alias CollabDrawWeb.Api.JSON

  intercept ["member_role_updated"]

  @impl true
  def join("board:" <> board_id, _params, socket) do
    with {id, ""} <- Integer.parse(board_id),
         %User{} = user <- socket.assigns[:current_user],
         {:ok, board} <- Boards.get_board(user, id),
         {:ok, board} <- Boards.ensure_public_membership(user, board),
         {:ok, state} <- BoardServer.get_state(id) do
      {:ok,
       %{
         board_id: id,
         role: board.current_user_role,
         objects: state.objects
       },
       socket
       |> assign(:board_id, id)
       |> assign(:current_user_role, board.current_user_role)}
    else
      {:error, :unavailable} -> {:error, %{reason: "board_unavailable"}}
      _ -> {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_in("new_stroke", params, socket) do
    if can_edit?(socket) do
      add_object(params, socket)
    else
      {:reply, {:error, %{reason: "forbidden"}}, socket}
    end
  end

  def handle_in("add_object", params, socket) do
    if can_edit?(socket) do
      add_object(params, socket)
    else
      {:reply, {:error, %{reason: "forbidden"}}, socket}
    end
  end

  def handle_in("sync", _params, socket) do
    case BoardServer.get_state(socket.assigns.board_id) do
      {:ok, state} ->
        {:reply,
         {:ok,
          %{
            board_id: socket.assigns.board_id,
            role: socket.assigns.current_user_role,
            objects: state.objects
          }}, socket}

      {:error, _reason} ->
        {:reply, {:error, %{reason: "board_unavailable"}}, socket}
    end
  end

  def handle_in("clear", _params, socket) do
    if can_edit?(socket) do
      case BoardServer.clear(socket.assigns.board_id, socket.assigns.current_user.id) do
        :ok ->
          {:reply, :ok, socket}

        {:error, _reason} ->
          {:reply, {:error, %{reason: "clear_failed"}}, socket}
      end
    else
      {:reply, {:error, %{reason: "forbidden"}}, socket}
    end
  end

  def handle_in(event, _params, socket) do
    {:reply, {:error, %{reason: "unknown_event", event: event}}, socket}
  end

  @impl true
  def handle_out("member_role_updated", payload, socket) do
    socket =
      if payload[:user_id] == socket.assigns.current_user.id do
        assign(socket, :current_user_role, role_atom(payload[:role]))
      else
        socket
      end

    push(socket, "member_role_updated", payload)
    {:noreply, socket}
  end

  defp add_object(params, socket) do
    case BoardServer.add_object(
           socket.assigns.board_id,
           socket.assigns.current_user.id,
           params
         ) do
      {:ok, object, created?} ->
        {:reply, {:ok, %{object: object, created: created?}}, socket}

      {:error, :invalid_object} ->
        {:reply, {:error, %{reason: "invalid_object"}}, socket}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:reply, {:error, %{reason: "invalid_object", errors: JSON.errors(changeset)}}, socket}

      {:error, _reason} ->
        {:reply, {:error, %{reason: "board_unavailable"}}, socket}
    end
  end

  defp can_edit?(socket) do
    socket.assigns[:current_user_role] in [:owner, :editor]
  end

  defp role_atom("owner"), do: :owner
  defp role_atom("editor"), do: :editor
  defp role_atom("viewer"), do: :viewer
  defp role_atom(_role), do: :viewer
end
