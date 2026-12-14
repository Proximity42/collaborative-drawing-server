defmodule CollabDrawWeb.ChannelCase do
  @moduledoc """
  Тестовый кейс для Phoenix Channels.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      @endpoint CollabDrawWeb.Endpoint

      import Phoenix.ChannelTest
      import CollabDrawWeb.ChannelCase
    end
  end

  setup tags do
    CollabDraw.DataCase.setup_sandbox(tags)
    :ok
  end
end
