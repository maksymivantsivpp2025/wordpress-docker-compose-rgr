# Розгортання WordPress веб-аплікації із використанням Docker Compose

**Дисципліна:** Операційні системи (РГР, 2026)  
**Університет:** НУ «Львівська політехніка», ІКНІ, Кафедра САП  
**Виконав:** Іванців Максим, студент групи ПП-24  
**Локальний домен:** `maksym-ivantsiv.local`

---

## Архітектура контейнерів

Проєкт реалізує багатоконтейнерний стек LEMP (Linux, Nginx, MySQL, PHP-FPM) у Docker Compose зі спільною bridge-мережею `app-network` та двома іменованими томами (`wordpress`, `dbdata`):

```text
  Браузер (HTTP :80 / HTTPS :443)
          │
          ▼
  ┌───────────────────────────┐
  │    webserver-ivantsiv     │  nginx:1.15.12-alpine
  │  301 HTTP -> HTTPS (SSL)  │  ./nginx-conf -> /etc/nginx/conf.d
  └─────────────┬─────────────┘
                │ FastCGI (:9000) усередині app-network
                ▼
  ┌───────────────────────────┐
  │    wordpress-ivantsiv     │  wordpress:5.1.1-fpm-alpine
  │   PHP-FPM + ядро WP       │  volume: wordpress -> /var/www/html
  └─────────────┬─────────────┘
                │ TCP (:3306) усередині app-network
                ▼
  ┌───────────────────────────┐
  │       db-ivantsiv         │  mysql:8.0 (mysql_native_password)
  │    База даних WordPress   │  volume: dbdata -> /var/lib/mysql
  └───────────────────────────┘
```

## Структура репозиторію

```text
wordpress-ivantsiv/
├── docker-compose.yml         # Опис сервісів db-ivantsiv, wordpress-ivantsiv, webserver-ivantsiv
├── .env.example               # Шаблон змінних середовища MySQL (без реальних паролів)
├── .gitignore                 # Виключає .env та приватні SSL-ключі/сертифікати (*.key, *.crt)
├── .dockerignore              # Виключає .env, .git та конфіги з контексту Docker
├── nginx-conf/
│   ├── nginx.conf             # Віртуальні хости :80 -> :443, SSL, FastCGI до wordpress-ivantsiv:9000
│   └── certs/.gitkeep         # Каталог для файлів сертифікатів
├── custom-page/
│   └── wordpress-page.html    # HTML-код власної сторінки WordPress
└── scripts/
    ├── setup-ubuntu.sh        # Автоналаштування SSL та запуск стеку в Ubuntu / WSL 2
    └── setup-windows.ps1      # Автоналаштування SSL та запуск стеку у Windows (Docker Desktop)
```

---

## Швидкий старт

### 1. Підготовка змінних середовища та домену

Скопіюйте шаблон `.env.example` у `.env` та задайте власні паролі:

```bash
cp .env.example .env
```

Пропишіть локальний домен у файл `hosts`:
- **Ubuntu / Linux (`/etc/hosts`):**
  ```text
  127.0.0.1 maksym-ivantsiv.local www.maksym-ivantsiv.local
  ```
- **Windows (`C:\Windows\System32\drivers\etc\hosts` від імені адміністратора):**
  ```text
  127.0.0.1 maksym-ivantsiv.local www.maksym-ivantsiv.local
  ```

### 2. Запуск на Ubuntu (WSL 2 або VM)

```bash
chmod +x scripts/setup-ubuntu.sh
./scripts/setup-ubuntu.sh
```

Скрипт автоматично згенерує ключ `nginx-conf/maksym-ivantsiv.key` (RSA 2048) та самопідписний сертифікат `nginx-conf/maksym-ivantsiv.crt` через OpenSSL (з SAN для `maksym-ivantsiv.local`), після чого підніме контейнери командою `docker compose up -d`.

### 3. Запуск на Windows (Docker Desktop)

```powershell
.\scripts\setup-windows.ps1
```

> **Примітка:** Якщо перед запуском на Windows контейнери працювали в Ubuntu WSL 2, спочатку зупиніть їх (`docker compose down`), щоб звільнити порти `80` та `443`.

---

## Перевірка роботи

```bash
# Статус контейнерів
docker compose ps

# Перевірка редіректу 80 -> 443
curl -I http://maksym-ivantsiv.local

# Перевірка HTTPS-відповіді WordPress
curl -kIL https://maksym-ivantsiv.local

# Перевірка полів SSL-сертифіката
openssl x509 -in nginx-conf/maksym-ivantsiv.crt -noout -subject -dates -ext subjectAltName
```

Після запуску відкрийте `https://maksym-ivantsiv.local` у браузері, завершіть стандартну інсталяцію WordPress і створіть власну сторінку з коду [`custom-page/wordpress-page.html`](custom-page/wordpress-page.html).
