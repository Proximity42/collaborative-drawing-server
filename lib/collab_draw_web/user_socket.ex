defmodule CollabDrawWeb.UserSocket do
  use Phoenix.Socket

  channel "board:*", CollabDrawWeb.BoardChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) when is_binary(token) do
    case CollabDraw.Accounts.verify_user_token(token) do
      {:ok, user} -> {:ok, assign(socket, :current_user, user)}
      _ -> :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(socket) do
    case socket.assigns[:current_user] do
      %{id: id} -> "user_socket:#{id}"
      _ -> nil
    end
  end
end
