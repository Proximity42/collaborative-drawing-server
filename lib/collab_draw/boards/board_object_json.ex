defmodule CollabDraw.Boards.BoardObjectJSON do
  @moduledoc false

  alias CollabDraw.Boards.BoardObject

  def object(%BoardObject{} = object) do
    %{
      id: object.id,
      board_id: object.board_id,
      object_id: object.object_id,
      kind: object.kind,
      payload: object.payload,
      z_index: object.z_index,
      version: object.version,
      created_by_id: object.created_by_id,
      updated_by_id: object.updated_by_id,
      inserted_at: datetime(object.inserted_at),
      updated_at: datetime(object.updated_at)
    }
  end

  defp datetime(nil), do: nil
  defp datetime(value), do: DateTime.to_iso8601(value)
end
