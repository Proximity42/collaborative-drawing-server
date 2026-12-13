defmodule CollabDrawWeb.Api.AuthController do
  use CollabDrawWeb, :controller

  alias CollabDraw.Accounts
  alias CollabDrawWeb.Api.JSON

  def register(conn, params) do
    case Accounts.register_user(payload(params)) do
      {:ok, user} ->
        conn
        |> put_status(:created)
        |> json(%{
          token: Accounts.generate_user_token(user),
          user: JSON.user(user)
        })

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: JSON.errors(changeset)})
    end
  end

  def login(conn, params) do
    {email, password} = login_credentials(params)

    case Accounts.authenticate_user(email, password) do
      {:ok, user} ->
        conn
        |> put_status(:ok)
        |> json(%{
          token: Accounts.generate_user_token(user),
          user: JSON.user(user)
        })

      {:error, :invalid_credentials} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "invalid_credentials"})
    end
  end

  defp payload(%{"user" => user}) when is_map(user), do: user
  defp payload(params) when is_map(params), do: params

  defp login_credentials(%{"user" => user}) when is_map(user) do
    {user["email"], user["password"]}
  end

  defp login_credentials(params) when is_map(params) do
    {params["email"], params["password"]}
  end
end
