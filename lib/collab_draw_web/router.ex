defmodule CollabDrawWeb.Router do
  use CollabDrawWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {CollabDrawWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :authenticated_api do
    plug :accepts, ["json"]
    plug CollabDrawWeb.Plugs.Auth
  end

  scope "/", CollabDrawWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  scope "/api", CollabDrawWeb.Api do
    pipe_through :api

    post "/register", AuthController, :register
    post "/login", AuthController, :login
  end

  scope "/api", CollabDrawWeb.Api do
    pipe_through :authenticated_api

    post "/boards/join", BoardController, :join
    get "/boards/:id/members", BoardController, :members
    post "/boards/:id/invite", BoardController, :invite
    patch "/boards/:id/members/:user_id", BoardController, :update_member
    patch "/boards/:id", BoardController, :update
    delete "/boards/:id", BoardController, :delete

    resources "/boards", BoardController, only: [:index, :create, :show]
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:collab_draw, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: CollabDrawWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
