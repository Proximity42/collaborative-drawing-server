defmodule CollabDraw.Repo do
  use Ecto.Repo,
    otp_app: :collab_draw,
    adapter: Ecto.Adapters.Postgres
end
