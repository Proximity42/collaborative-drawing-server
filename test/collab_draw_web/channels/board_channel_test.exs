defmodule CollabDrawWeb.BoardChannelTest do
  use CollabDrawWeb.ChannelCase, async: false

  import Ecto.Query

  alias CollabDraw.Accounts
  alias CollabDraw.Boards
  alias CollabDraw.Boards.BoardObject
  alias CollabDraw.Boards.BoardServer
  alias CollabDraw.Repo
  alias CollabDrawWeb.BoardChannel
  alias CollabDrawWeb.UserSocket

  setup do
    user = create_user()
    board = create_board(user)
    token = Accounts.generate_user_token(user)

    on_exit(fn -> BoardServer.stop(board.id) end)

    %{user: user, board: board, token: token}
  end

  test "socket connects with a valid token", %{token: token} do
    assert {:ok, _socket} = connect(UserSocket, %{"token" => token})
    assert :error = connect(UserSocket, %{})
    assert :error = connect(UserSocket, %{"token" => "invalid-token"})
  end

  test "join returns the current board state", %{board: board, token: token} do
    socket = connect_socket(token)

    assert {:ok, %{board_id: board_id, role: :owner, objects: []}, _socket} =
             subscribe_and_join(socket, BoardChannel, "board:#{board.id}")

    assert board_id == board.id
  end

  test "new_stroke persists the object and broadcasts it", %{board: board, token: token} do
    socket = join_board(board, token)

    ref =
      push(socket, "new_stroke", %{
        "object_id" => "stroke-1",
        "kind" => "stroke",
        "payload" => %{
          "colorArgb" => 4_279_468_800,
          "width" => 8.0,
          "points" => [
            %{"x" => 10.0, "y" => 20.0},
            %{"x" => 30.0, "y" => 40.0}
          ]
        }
      })

    assert_reply ref, :ok, %{object: object, created: true}
    assert object.object_id == "stroke-1"
    assert object.kind == "stroke"
    assert_push "object_added", %{object: pushed}
    assert pushed.object_id == "stroke-1"

    assert %BoardObject{} =
             Repo.get_by(BoardObject, board_id: board.id, object_id: "stroke-1")
  end

  test "add_object is accepted as an alias for new_stroke", %{board: board, token: token} do
    socket = join_board(board, token)

    ref =
      push(socket, "add_object", %{
        "object_id" => "shape-1",
        "kind" => "shape",
        "payload" => %{"type" => "rectangle"}
      })

    assert_reply ref, :ok, %{object: object, created: true}
    assert object.object_id == "shape-1"
    assert_push "object_added", %{object: pushed}
    assert pushed.kind == "shape"
  end

  test "a second client receives the current state on join", %{board: board, token: token} do
    first_socket = join_board(board, token)

    ref =
      push(first_socket, "new_stroke", %{
        "object_id" => "shared-stroke",
        "kind" => "stroke",
        "payload" => %{"points" => []}
      })

    assert_reply ref, :ok, %{created: true}

    # Перезапускаем BoardServer, чтобы проверить загрузку состояния из БД.
    BoardServer.stop(board.id)

    second_socket = connect_socket(token)

    assert {:ok, %{objects: [object]}, _socket} =
             subscribe_and_join(
               second_socket,
               BoardChannel,
               "board:#{board.id}"
             )

    assert object.object_id == "shared-stroke"
  end

  test "a broadcast reaches every joined client", %{board: board, token: token} do
    first_socket = join_board(board, token)
    _second_socket = join_board(board, token)

    ref =
      push(first_socket, "new_stroke", %{
        "object_id" => "broadcast-stroke",
        "kind" => "stroke",
        "payload" => %{}
      })

    assert_reply ref, :ok, %{created: true}
    assert_push "object_added", %{object: first_object}
    assert_push "object_added", %{object: second_object}
    assert first_object.object_id == "broadcast-stroke"
    assert second_object.object_id == "broadcast-stroke"
  end

  test "duplicate object_id is idempotent", %{board: board, token: token} do
    socket = join_board(board, token)
    params = %{"object_id" => "stroke-dup", "kind" => "stroke", "payload" => %{}}

    ref1 = push(socket, "new_stroke", params)
    assert_reply ref1, :ok, %{created: true}

    ref2 = push(socket, "new_stroke", params)
    assert_reply ref2, :ok, %{created: false}

    assert Repo.aggregate(
             from(object in BoardObject, where: object.board_id == ^board.id),
             :count,
             :id
           ) == 1
  end

  test "clear removes all objects and broadcasts board_cleared", %{
    board: board,
    token: token
  } do
    socket = join_board(board, token)

    ref =
      push(socket, "new_stroke", %{
        "object_id" => "to-clear",
        "kind" => "stroke",
        "payload" => %{}
      })

    assert_reply ref, :ok, %{created: true}

    clear_ref = push(socket, "clear", %{})
    assert_reply clear_ref, :ok
    assert_push "board_cleared", %{}

    assert {:ok, %{objects: []}} = BoardServer.get_state(board.id)
    refute Repo.get_by(BoardObject, board_id: board.id, object_id: "to-clear")
  end

  test "sync returns the current state on demand", %{board: board, token: token} do
    socket = join_board(board, token)

    ref =
      push(socket, "new_stroke", %{
        "object_id" => "sync-stroke",
        "kind" => "stroke",
        "payload" => %{}
      })

    assert_reply ref, :ok, %{created: true}

    sync_ref = push(socket, "sync", %{})

    assert_reply sync_ref, :ok, %{board_id: board_id, objects: [object]}
    assert board_id == board.id
    assert object.object_id == "sync-stroke"
  end

  test "board metadata updates are broadcast to connected clients", %{
    board: board,
    user: owner,
    token: token
  } do
    socket = join_board(board, token)

    assert {:ok, updated_board} =
             Boards.update_board(owner, board.id, %{
               "title" => "Обновлённая доска",
               "description" => "Новое описание"
             })

    assert updated_board.title == "Обновлённая доска"

    assert_push "board_updated", %{
      board_id: board_id,
      title: "Обновлённая доска",
      description: "Новое описание"
    }

    assert board_id == board.id
    assert is_pid(socket.channel_pid)
  end

  test "role changes are broadcast and immediately affect channel permissions", %{
    board: board,
    user: owner,
    token: owner_token
  } do
    invited_user = create_user()
    {:ok, board_with_invite} = Boards.create_invite(owner, board.id)
    {:ok, _joined} = Boards.join_by_invite_code(invited_user, board_with_invite.invite_code)

    invited_token = Accounts.generate_user_token(invited_user)
    editor_socket = join_board(board, invited_token)
    owner_socket = join_board(board, owner_token)

    assert {:ok, _member} =
             Boards.update_member_role(owner, board.id, invited_user.id, :viewer)

    assert_push "member_role_updated", %{user_id: user_id, role: "viewer"}
    assert user_id == invited_user.id

    assert_push "member_role_updated", %{user_id: second_user_id, role: "viewer"}
    assert second_user_id == invited_user.id

    ref =
      push(editor_socket, "new_stroke", %{
        "object_id" => "after-demotion",
        "kind" => "stroke",
        "payload" => %{}
      })

    assert_reply ref, :error, %{reason: "forbidden"}

    sync_ref = push(editor_socket, "sync", %{})
    assert_reply sync_ref, :ok, %{role: :viewer}

    assert is_pid(owner_socket.channel_pid)
  end

  test "invited editor can draw but a viewer cannot", %{
    board: board,
    user: owner,
    token: owner_token
  } do
    invited_user = create_user()
    {:ok, board_with_invite} = Boards.create_invite(owner, board.id)
    {:ok, joined} = Boards.join_by_invite_code(invited_user, board_with_invite.invite_code)
    assert joined.current_user_role == :editor

    invited_token = Accounts.generate_user_token(invited_user)
    editor_socket = join_board(board, invited_token)

    editor_ref =
      push(editor_socket, "new_stroke", %{
        "object_id" => "editor-stroke",
        "kind" => "stroke",
        "payload" => %{}
      })

    assert_reply editor_ref, :ok, %{created: true}

    assert {:ok, _member} =
             Boards.update_member_role(owner, board.id, invited_user.id, :viewer)

    viewer_join_socket = connect_socket(invited_token)

    assert {:ok, %{role: :viewer}, viewer_socket} =
             subscribe_and_join(viewer_join_socket, BoardChannel, "board:#{board.id}")

    viewer_ref =
      push(viewer_socket, "new_stroke", %{
        "object_id" => "viewer-stroke",
        "kind" => "stroke",
        "payload" => %{}
      })

    assert_reply viewer_ref, :error, %{reason: "forbidden"}

    sync_ref = push(viewer_socket, "sync", %{})
    assert_reply sync_ref, :ok, %{role: :viewer}
    assert is_binary(owner_token)
  end

  test "a non-member cannot join a board", %{board: board} do
    other_user = create_user()
    socket = connect_socket(Accounts.generate_user_token(other_user))

    assert {:error, %{reason: "forbidden"}} =
             subscribe_and_join(socket, BoardChannel, "board:#{board.id}")
  end

  test "a non-member can join a public board as a viewer", %{
    board: board,
    user: owner
  } do
    {:ok, _board} =
      Boards.update_board(owner, board.id, %{"visibility" => "public"})

    other_user = create_user()
    token = Accounts.generate_user_token(other_user)
    socket = connect_socket(token)

    assert {:ok, %{role: :viewer}, viewer_socket} =
             subscribe_and_join(socket, BoardChannel, "board:#{board.id}")

    assert {:ok, members} = Boards.list_board_members(owner, board.id)
    assert Enum.any?(members, &(&1.user_id == other_user.id and &1.role == :viewer))

    ref =
      push(viewer_socket, "new_stroke", %{
        "object_id" => "public-write",
        "kind" => "stroke",
        "payload" => %{}
      })

    assert_reply ref, :error, %{reason: "forbidden"}
  end

  test "there is one BoardServer process per board", %{board: board} do
    assert {:ok, pid1} = BoardServer.ensure_started(board.id)
    assert {:ok, pid2} = BoardServer.ensure_started(board.id)
    assert pid1 == pid2
  end

  defp join_board(board, token) do
    socket = connect_socket(token)

    assert {:ok, _reply, socket} =
             subscribe_and_join(socket, BoardChannel, "board:#{board.id}")

    socket
  end

  defp connect_socket(token) do
    assert {:ok, socket} = connect(UserSocket, %{"token" => token})
    socket
  end

  defp create_user do
    email = "channel-test-#{System.unique_integer([:positive])}@example.com"

    {:ok, user} =
      Accounts.register_user(%{
        "email" => email,
        "password" => "password123",
        "display_name" => "Channel User"
      })

    user
  end

  defp create_board(user) do
    {:ok, board} =
      Boards.create_board(user, %{
        "title" => "Channel board",
        "description" => "Test board"
      })

    board
  end
end
