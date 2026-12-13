defmodule CollabDraw.Accounts.Password do
  @moduledoc false

  @iterations 210_000
  @salt_size 16
  @hash_size 32
  @prefix "pbkdf2_sha256"

  def hash_password(password) when is_binary(password) do
    salt = :crypto.strong_rand_bytes(@salt_size)

    hash =
      :crypto.pbkdf2_hmac(
        :sha256,
        password,
        salt,
        @iterations,
        @hash_size
      )

    Enum.join(
      [
        @prefix,
        Integer.to_string(@iterations),
        Base.encode64(salt),
        Base.encode64(hash)
      ],
      "$"
    )
  end

  def verify_password(password, encoded) when is_binary(password) and is_binary(encoded) do
    with [@prefix, iterations, salt, expected] <- String.split(encoded, "$", parts: 4),
         {iterations, ""} <- Integer.parse(iterations),
         {:ok, salt} <- Base.decode64(salt),
         {:ok, expected} <- Base.decode64(expected) do
      actual =
        :crypto.pbkdf2_hmac(
          :sha256,
          password,
          salt,
          iterations,
          byte_size(expected)
        )

      Plug.Crypto.secure_compare(actual, expected)
    else
      _ -> false
    end
  end

  def verify_password(_password, _encoded), do: false
end
