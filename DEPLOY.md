# Развёртывание на облачном VPS через Docker Compose

## Что поднимается

`docker-compose.yml` запускает четыре сервиса:

- `db` — PostgreSQL с постоянным volume;
- `migrate` — одноразовый запуск миграций перед стартом приложения;
- `app` — production-релиз CollabDraw (Elixir/Phoenix), доступный только внутри Docker-сети;
- `caddy` — HTTPS-реверс-прокси, который принимает запросы на 80/443 и проксирует их на `app:4000`.

Наружу открываются только порты 80 и 443. Порт 4000 приложения не публикуется.

## Требования

- VPS с Ubuntu/Debian и публичным IPv4;
- установленные Docker Engine и Docker Compose;
- домен, A-запись которого указывает на IP VPS;
- открытые в firewall/security group порты 80 и 443.

Без реального домена для теста можно использовать сервис `sslip.io`: если IP VPS равен `203.0.113.10`, укажите домен `203.0.113.10.sslip.io`. Для постоянной работы лучше использовать свой домен.

## Установка Docker на VPS

```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker "$USER"
```

После этого перезайдите в SSH-сессию.

## Настройка проекта

Скопируйте папку серверного проекта на VPS и перейдите в неё:

```bash
cd /opt/collabdraw
cp .env.example .env
nano .env
```

В `.env` укажите:

```dotenv
DOMAIN=draw.example.com
SECRET_KEY_BASE=длинная_случайная_строка
DB_USER=collab_draw
DB_PASSWORD=длинный_случайный_пароль
DB_NAME=collab_draw_prod
POOL_SIZE=10
```

Секреты можно сгенерировать командами:

```bash
openssl rand -hex 48
openssl rand -hex 24
```

Первая команда — для `SECRET_KEY_BASE`, вторая — для `DB_PASSWORD`. Не используйте пароль с символами, требующими URL-кодирования; hex-пароль безопасен.

Домен в `DOMAIN` указывается без `https://` и без пути.

## Запуск

```bash
docker compose up -d --build
docker compose ps
docker compose logs -f app
```

Миграции выполняются автоматически сервисом `migrate` до старта приложения. Caddy автоматически получит HTTPS-сертификат после того, как домен начнёт указывать на VPS.

Проверка API:

```bash
curl -i https://draw.example.com/api/boards
```

Ожидаемый ответ без токена:

```text
HTTP/2 401
```

## Подключение Android-приложения

В `local.properties` Android-проекта укажите публичный адрес:

```properties
API_BASE_URL=https://draw.example.com/
```

Пересоберите APK:

```powershell
.\gradlew.bat assembleDebug
```

После этого один и тот же APK можно устанавливать на любые телефоны с доступом в интернет. Для WebSocket приложение автоматически использует `wss://`.

## Обновление сервера

```bash
git pull
docker compose up -d --build
```

## Просмотр логов и резервная копия

```bash
docker compose logs -f app
docker compose logs -f caddy
```

Резервная копия базы:

```bash
docker compose exec db pg_dump -U collab_draw collab_draw_prod > backup.sql
```

## Остановка

```bash
docker compose down
```

Команда `docker compose down -v` также удалит volume с базой данных. Используйте её только если данные действительно нужно удалить.

## Если Caddy не получает сертификат

Проверьте:

1. A-запись домена указывает на публичный IP VPS.
2. Порты 80 и 443 открыты в firewall и security group облака.
3. В `.env` указан правильный домен без `https://`.
4. В логах Caddy нет ошибок ACME:

```bash
docker compose logs -f caddy
```
