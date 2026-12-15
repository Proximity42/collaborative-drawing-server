defmodule CollabDrawWeb.Api.BoardControllerTest do
  use CollabDrawWeb.ConnCase, async: true

  @password "password123"

  test "POST /api/boards creates a board and owner membership", %{conn: conn} do
    {conn, _user} = register_and_login(conn)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards", %{
        "title" => "My board",
        "description" => "Board description",
        "visibility" => "private"
      })

    assert %{"data" => board} = json_response(conn, 201)
    assert board["title"] == "My board"
    assert board["role"] == "owner"
    assert board["visibility"] == "private"
    assert board["owner"]["email"]
  end

  test "GET /api/boards returns only the current user's boards", %{conn: conn} do
    {conn, _user} = register_and_login(conn)
    create_board(conn, "First board")
    create_board(conn, "Second board")

    conn = get(conn, "/api/boards")

    assert %{"data" => boards} = json_response(conn, 200)
    assert length(boards) == 2
    assert Enum.sort(Enum.map(boards, & &1["title"])) == ["First board", "Second board"]
    assert Enum.all?(boards, &(&1["role"] == "owner"))
  end

  test "GET /api/boards/:id returns a board for a member", %{conn: conn} do
    {conn, _user} = register_and_login(conn)
    board = create_board(conn, "Single board")

    conn = get(conn, "/api/boards/#{board["id"]}")

    assert %{"data" => returned_board} = json_response(conn, 200)
    assert returned_board["id"] == board["id"]
    assert returned_board["title"] == "Single board"
  end

  test "GET /api/boards/:id returns 404 for another user's board", %{conn: conn} do
    {owner_conn, _owner} = register_and_login(conn)
    board = create_board(owner_conn, "Private board")

    {other_conn, _other_user} = register_and_login(build_conn())

    conn = get(other_conn, "/api/boards/#{board["id"]}")

    assert %{"error" => "not_found"} = json_response(conn, 404)
  end

  test "GET /api/boards requires authentication", %{conn: conn} do
    conn = get(conn, "/api/boards")
    assert %{"error" => "unauthorized"} = json_response(conn, 401)
  end

  test "POST /api/boards validates required fields", %{conn: conn} do
    {conn, _user} = register_and_login(conn)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards", %{})

    assert %{"errors" => errors} = json_response(conn, 422)
    assert errors["title"]
  end

  test "owner can create an invite code and another user can join as editor", %{
    conn: owner_conn
  } do
    {owner_conn, _owner} = register_and_login(owner_conn)
    board = create_board(owner_conn, "Invite board")

    invite_conn =
      owner_conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards/#{board["id"]}/invite", %{})

    assert %{"invite_code" => code, "invite_link" => link} = json_response(invite_conn, 200)
    assert is_binary(code)
    assert link == "collabdraw://invite/#{code}"

    {other_conn, _other_user} = register_and_login(build_conn())

    join_conn =
      other_conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards/join", %{"invite_code" => link})

    assert %{"data" => joined} = json_response(join_conn, 200)
    assert joined["id"] == board["id"]
    assert joined["role"] == "editor"

    list_conn = get(other_conn, "/api/boards")
    assert %{"data" => boards} = json_response(list_conn, 200)
    assert Enum.any?(boards, &(&1["id"] == board["id"]))
  end

  test "join rejects an invalid invite code", %{conn: conn} do
    {conn, _user} = register_and_login(conn)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards/join", %{"invite_code" => "unknown-code"})

    assert %{"error" => "invalid_invite"} = json_response(conn, 404)
  end

  test "owner can change a member role but a non-owner cannot", %{conn: conn} do
    {owner_conn, owner} = register_and_login(conn)
    board = create_board(owner_conn, "Roles board")

    invite_conn =
      owner_conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards/#{board["id"]}/invite", %{})

    %{"invite_code" => code} = json_response(invite_conn, 200)
    {other_conn, other} = register_and_login(build_conn())

    other_conn
    |> put_req_header("content-type", "application/json")
    |> post("/api/boards/join", %{"invite_code" => code})
    |> json_response(200)

    update_conn =
      owner_conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/boards/#{board["id"]}/members/#{other["id"]}", %{"role" => "viewer"})

    assert %{"data" => %{"user_id" => user_id, "role" => "viewer"}} =
             json_response(update_conn, 200)

    assert user_id == other["id"]

    forbidden_conn =
      other_conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/boards/#{board["id"]}/members/#{owner["id"]}", %{"role" => "viewer"})

    assert %{"error" => "forbidden"} = json_response(forbidden_conn, 403)
  end

  defp register_and_login(conn) do
    email = "board-test-#{System.unique_integer([:positive])}@example.com"

    register =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/register", %{
        "email" => email,
        "password" => @password,
        "display_name" => "Board Test"
      })

    %{"token" => token, "user" => user} = json_response(register, 201)

    conn = put_req_header(conn, "authorization", "Bearer " <> token)
    {conn, user}
  end

  defp create_board(conn, title) do
    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards", %{"title" => title})

    %{"data" => board} = json_response(conn, 201)
    board
  end
end
