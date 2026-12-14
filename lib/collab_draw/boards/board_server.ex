defmodule CollabDraw.Boards.BoardServer do
  @moduledoc """
  Один GenServer на активную доску.

  Процесс держит текущее содержимое доски в памяти, сохраняет изменения
  в PostgreSQL и рассылает события всем подписчикам канала через PubSub.
  """

  use GenServer

  import Ecto.Query

  alias CollabDraw.Boards.{BoardObject, BoardObjectJSON}
  alias CollabDraw.Repo

  @registry CollabDraw.BoardRegistry
  @supervisor CollabDraw.BoardSupervisor
  @pubsub CollabDraw.PubSub
  @topic_prefix "board:"

  def start_link(board_id) do
    GenServer.start_link(__MODULE__, board_id, name: via_tuple(board_id))
  end

  def child_spec(board_id) do
    %{
      id: {__MODULE__, board_id},
      start: {__MODULE__, :start_link, [board_id]},
      restart: :transient,
      type: :worker
    }
  end

  def ensure_started(board_id) when is_integer(board_id) do
    case Registry.lookup(@registry, board_id) do
      [{pid, _}] ->
        {:ok, pid}

      [] ->
        case DynamicSupervisor.start_child(@supervisor, {__MODULE__, board_id}) do
          {:ok, pid} ->
            {:ok, pid}

          {:error, {:already_started, pid}} ->
            {:ok, pid}

          {:error, {:already_present, _}} ->
            case Registry.lookup(@registry, board_id) do
              [{pid, _}] -> {:ok, pid}
              [] -> {:error, :unavailable}
            end

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  def get_state(board_id) when is_integer(board_id) do
    with {:ok, pid} <- ensure_started(board_id) do
      call(pid, :state)
    end
  end

  def add_object(board_id, user_id, attrs)
      when is_integer(board_id) and is_integer(user_id) do
    with {:ok, pid} <- ensure_started(board_id) do
      call(pid, {:add_object, user_id, attrs})
    end
  end

  def clear(board_id, user_id) when is_integer(board_id) and is_integer(user_id) do
    with {:ok, pid} <- ensure_started(board_id) do
      call(pid, {:clear, user_id})
    end
  end

  def stop(board_id) when is_integer(board_id) do
    case Registry.lookup(@registry, board_id) do
      [{pid, _}] -> DynamicSupervisor.terminate_child(@supervisor, pid)
      [] -> :ok
    end
  end

  @impl true
  def init(board_id) do
    {:ok, %{board_id: board_id, objects: load_objects(board_id)}}
  end

  @impl true
  def handle_call(:state, _from, state) do
    objects =
      state.objects
      |> Map.values()
      |> Enum.sort_by(&{&1.z_index, &1.object_id})

    {:reply, {:ok, %{objects: objects}}, state}
  end

  def handle_call({:add_object, user_id, attrs}, _from, state) do
    case normalize_object(attrs, state) do
      {:ok, object_attrs} ->
        case Map.get(state.objects, object_attrs.object_id) do
          nil ->
            changeset =
              BoardObject.changeset(%BoardObject{}, %{
                board_id: state.board_id,
                object_id: object_attrs.object_id,
                kind: object_attrs.kind,
                payload: object_attrs.payload,
                z_index: object_attrs.z_index,
                version: 1,
                created_by_id: user_id,
                updated_by_id: user_id
              })

            case Repo.insert(changeset) do
              {:ok, object} ->
                object_json = BoardObjectJSON.object(object)
                broadcast(state.board_id, "object_added", %{object: object_json})
                objects = Map.put(state.objects, object.object_id, object_json)
                {:reply, {:ok, object_json, true}, %{state | objects: objects}}

              {:error, changeset} ->
                {:reply, {:error, changeset}, state}
            end

          existing ->
            {:reply, {:ok, existing, false}, state}
        end

      :error ->
        {:reply, {:error, :invalid_object}, state}
    end
  end

  def handle_call({:clear, _user_id}, _from, state) do
    Repo.delete_all(from object in BoardObject, where: object.board_id == ^state.board_id)
    broadcast(state.board_id, "board_cleared", %{})
    {:reply, :ok, %{state | objects: %{}}}
  end

  defp load_objects(board_id) do
    from(object in BoardObject,
      where: object.board_id == ^board_id and is_nil(object.deleted_at),
      order_by: [asc: object.z_index, asc: object.object_id]
    )
    |> Repo.all()
    |> Map.new(fn object -> {object.object_id, BoardObjectJSON.object(object)} end)
  end

  defp normalize_object(attrs, state) when is_map(attrs) do
    object_id = attrs["object_id"] || attrs["id"] || Ecto.UUID.generate()
    kind = attrs["kind"] || "stroke"
    payload = attrs["payload"] || %{}
    z_index = attrs["z_index"] || next_z_index(state)

    if is_binary(object_id) and object_id != "" and is_binary(kind) and kind != "" and
         is_map(payload) and is_integer(z_index) do
      {:ok, %{object_id: object_id, kind: kind, payload: payload, z_index: z_index}}
    else
      :error
    end
  end

  defp normalize_object(_attrs, _state), do: :error

  defp next_z_index(state) do
    state.objects
    |> Map.values()
    |> Enum.map(& &1.z_index)
    |> Enum.max(fn -> -1 end)
    |> Kernel.+(1)
  end

  defp broadcast(board_id, event, payload) do
    Phoenix.Channel.Server.broadcast!(
      @pubsub,
      "#{@topic_prefix}#{board_id}",
      event,
      payload
    )
  end

  defp call(pid, message) do
    GenServer.call(pid, message)
  catch
    :exit, _reason -> {:error, :unavailable}
  end

  defp via_tuple(board_id) do
    {:via, Registry, {@registry, board_id}}
  end
end
