defmodule CollabDrawWeb.PageController do
  use CollabDrawWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
