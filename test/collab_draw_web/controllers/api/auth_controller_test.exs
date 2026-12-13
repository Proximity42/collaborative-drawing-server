defmodule CollabDrawWeb.Api.AuthControllerTest do
  use CollabDrawWeb.ConnCase, async: true

  @password "password123"

  test "POST /api/register creates a user and returns a token", %{conn: conn} do
    email = unique_email()

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/register", %{
        "email" => email,
        "password" => @password,
        "display_name" => "Test User"
      })

    assert %{"token" => token, "user" => user} = json_response(conn, 201)
    assert is_binary(token)
    assert user["email"] == email
    assert user["display_name"] == "Test User"
    refute Map.has_key?(user, "password_hash")
  end

  test "POST /api/register rejects an invalid payload", %{conn: conn} do
    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/register", %{"email" => "not-an-email"})

    assert %{"errors" => errors} = json_response(conn, 422)
    assert errors["email"]
    assert errors["password"]
  end

  test "POST /api/login returns a token for valid credentials", %{conn: conn} do
    email = register_user(conn)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/login", %{"email" => email, "password" => @password})

    assert %{"token" => token, "user" => user} = json_response(conn, 200)
    assert is_binary(token)
    assert user["email"] == email
  end

  test "POST /api/login rejects invalid credentials", %{conn: conn} do
    email = register_user(conn)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/login", %{"email" => email, "password" => "wrong-password"})

    assert %{"error" => "invalid_credentials"} = json_response(conn, 401)
  end

  defp register_user(conn) do
    email = unique_email()

    conn
    |> put_req_header("content-type", "application/json")
    |> post("/api/register", %{
      "email" => email,
      "password" => @password,
      "display_name" => "Test User"
    })

    email
  end

  defp unique_email do
    "auth-test-#{System.unique_integer([:positive])}@example.com"
  end
end
