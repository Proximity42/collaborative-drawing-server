defmodule CollabDraw.Accounts do
  @moduledoc """
  Пользователи, регистрация, вход и токены API.
  """

  alias CollabDraw.Repo
  alias CollabDraw.Accounts.{Password, User}

  @token_salt "user auth"
  @token_max_age 30 * 24 * 60 * 60

  def register_user(attrs) do
    changeset = User.registration_changeset(%User{}, attrs)

    if changeset.valid? do
      password = Ecto.Changeset.get_change(changeset, :password)

      changeset
      |> Ecto.Changeset.put_change(:password_hash, Password.hash_password(password))
      |> Repo.insert()
    else
      {:error, changeset}
    end
  end

  def authenticate_user(email, password) do
    with email when is_binary(email) <- email,
         password when is_binary(password) <- password,
         %User{} = user <- Repo.get_by(User, email: String.downcase(email)),
         true <- Password.verify_password(password, user.password_hash) do
      {:ok, user}
    else
      _ -> {:error, :invalid_credentials}
    end
  end

  def get_user(id) when is_integer(id) do
    case Repo.get(User, id) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end

  def get_user(_id), do: {:error, :not_found}

  def generate_user_token(%User{id: id}) do
    Phoenix.Token.sign(CollabDrawWeb.Endpoint, @token_salt, id)
  end

  def verify_user_token(token) when is_binary(token) do
    case Phoenix.Token.verify(
           CollabDrawWeb.Endpoint,
           @token_salt,
           token,
           max_age: @token_max_age
         ) do
      {:ok, user_id} -> get_user(user_id)
      {:error, _reason} -> {:error, :invalid_token}
    end
  end

  def verify_user_token(_token), do: {:error, :invalid_token}
end
