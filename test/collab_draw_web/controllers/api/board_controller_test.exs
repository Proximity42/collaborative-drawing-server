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

    assert %{
             "data" => %{
               "user_id" => user_id,
               "role" => "viewer",
               "display_name" => display_name,
               "email" => email
             }
           } =
             json_response(update_conn, 200)

    assert user_id == other["id"]
    assert display_name == "Board Test"
    assert is_binary(email)

    forbidden_conn =
      other_conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/boards/#{board["id"]}/members/#{owner["id"]}", %{"role" => "viewer"})

    assert %{"error" => "forbidden"} = json_response(forbidden_conn, 403)
  end

  test "public boards are visible to other users as viewers", %{conn: conn} do
    {owner_conn, _owner} = register_and_login(conn)
    board = create_board(owner_conn, "Public board", "public")
    {other_conn, other_user} = register_and_login(build_conn())

    list_conn = get(other_conn, "/api/boards")
    assert %{"data" => boards} = json_response(list_conn, 200)
    public_board = Enum.find(boards, &(&1["id"] == board["id"]))
    assert public_board["role"] == "viewer"

    show_conn = get(other_conn, "/api/boards/#{board["id"]}")
    assert %{"data" => %{"role" => "viewer"}} = json_response(show_conn, 200)

    members_conn = get(owner_conn, "/api/boards/#{board["id"]}/members")
    assert %{"data" => members} = json_response(members_conn, 200)
    public_viewer = Enum.find(members, &(&1["user_id"] == other_user["id"]))
    assert public_viewer["role"] == "viewer"

    role_conn =
      owner_conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/boards/#{board["id"]}/members/#{other_user["id"]}", %{
        "role" => "editor"
      })

    assert %{"data" => %{"role" => "editor"}} = json_response(role_conn, 200)
  end

  test "owner can edit and delete a board but other users cannot", %{conn: conn} do
    {owner_conn, _owner} = register_and_login(conn)
    board = create_board(owner_conn, "Editable board")
    {other_conn, _other_user} = register_and_login(build_conn())

    update_conn =
      owner_conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/boards/#{board["id"]}", %{
        "title" => "Renamed board",
        "description" => "New description"
      })

    assert %{"data" => updated} = json_response(update_conn, 200)
    assert updated["title"] == "Renamed board"
    assert updated["description"] == "New description"

    forbidden_conn =
      other_conn
      |> put_req_header("content-type", "application/json")
      |> patch("/api/boards/#{board["id"]}", %{"title" => "Hacked"})

    assert %{"error" => "not_found"} = json_response(forbidden_conn, 404)

    delete_forbidden = delete(other_conn, "/api/boards/#{board["id"]}")
    assert %{"error" => "not_found"} = json_response(delete_forbidden, 404)

    delete_conn = delete(owner_conn, "/api/boards/#{board["id"]}")
    assert %{"ok" => true} = json_response(delete_conn, 200)
    assert json_response(get(owner_conn, "/api/boards/#{board["id"]}"), 404)
  end

  test "owner can list board members", %{conn: conn} do
    {owner_conn, owner} = register_and_login(conn)
    board = create_board(owner_conn, "Members board")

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

    members_conn = get(owner_conn, "/api/boards/#{board["id"]}/members")
    assert %{"data" => members} = json_response(members_conn, 200)

    owner_member = Enum.find(members, &(&1["user_id"] == owner["id"]))
    other_member = Enum.find(members, &(&1["user_id"] == other["id"]))
    assert owner_member["role"] == "owner"
    assert other_member["role"] == "editor"
    assert other_member["display_name"]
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

  defp create_board(conn, title, visibility \\ "private") do
    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/boards", %{"title" => title, "visibility" => visibility})

    %{"data" => board} = json_response(conn, 201)
    board
  end
end
