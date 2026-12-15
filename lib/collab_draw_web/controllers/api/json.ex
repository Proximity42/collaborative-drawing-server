defmodule CollabDrawWeb.Api.JSON do
  @moduledoc false

  alias CollabDraw.Accounts.User

  def user(%User{} = user) do
    %{
      id: user.id,
      email: user.email,
      display_name: user.display_name,
      avatar_url: user.avatar_url,
      inserted_at: datetime(user.inserted_at)
    }
  end

  def board(board) do
    %{
      id: board.id,
      title: board.title,
      description: board.description,
      visibility: board.visibility,
      invite_code: board.invite_code,
      invite_link: invite_link(board.invite_code),
      preview_url: board.preview_url,
      version: board.version,
      owner_id: board.owner_id,
      role: role(board.current_user_role),
      owner: owner(board.owner),
      inserted_at: datetime(board.inserted_at),
      updated_at: datetime(board.updated_at)
    }
  end

  def invite_link(nil), do: nil
  def invite_link(code), do: "collabdraw://invite/#{code}"

  def errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Enum.reduce(opts, message, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end

  def member(member) do
    %{
      user_id: member.user_id,
      role: role(member.role),
      display_name: member.display_name,
      email: member.email
    }
  end

  defp owner(%User{} = user), do: user(user)
  defp owner(_), do: nil

  defp role(nil), do: nil
  defp role(role), do: Atom.to_string(role)

  defp datetime(nil), do: nil
  defp datetime(value), do: DateTime.to_iso8601(value)
end
