# syntax=docker/dockerfile:1

FROM elixir:1.17-alpine AS build

RUN apk add --no-cache build-base ca-certificates git

WORKDIR /app
ENV MIX_ENV=prod

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
COPY config config

RUN mix deps.get --only prod
RUN mix deps.compile

COPY priv priv
COPY lib lib
COPY assets assets

RUN mix compile
RUN mix assets.deploy
RUN mix release

FROM alpine:3.24 AS release

RUN apk add --no-cache libgcc libstdc++ ncurses-libs openssl

WORKDIR /app

RUN chown nobody:root /app

COPY --from=build --chown=nobody:root /app/_build/prod/rel/collab_draw ./

USER nobody

EXPOSE 4000

CMD ["/app/bin/collab_draw", "start"]
