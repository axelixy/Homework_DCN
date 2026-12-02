# Achievement #2

Клиент ↔ веб-сервер Nginx ↔ сервер приложений Python/FastAPI ↔ база данных PostgreSQL.

| Сложность | Решение |
| --- | --- |
| Стандартная | [Диаграмма компонентов](01_standard/components.svg) · [PlantUML](01_standard/components.puml) |
| Средняя | [Диаграмма последовательностей](02_medium/sequence.svg) · [PlantUML](02_medium/sequence.puml) |
| Высокая | [Реализация на Python](03_high/app.py) · [Docker Compose](03_high/compose.yaml) |

## Домашнее задание: Docker image и переменные окружения

Приложение упаковано в образ `achievement2-app:latest` через
[Dockerfile](03_high/Dockerfile). PostgreSQL и Nginx запускаются отдельными
контейнерами через Compose. Образ приложения не содержит учётных данных:
настройки передаются при запуске, поэтому их изменение не требует пересборки.

Нужен Docker с поддержкой Linux-контейнеров и Docker Compose. Команды ниже
выполняются в PowerShell из корня репозитория.

### Запуск

```powershell
Set-Location 'Achievement #2/03_high'
Copy-Item .env.example .env
```

В `.env` замените `PGPASSWORD` на свой пароль, затем выполните:

```powershell
docker compose up --build -d --wait
Invoke-RestMethod http://localhost:8080/health
Invoke-RestMethod -Method Post -Uri http://localhost:8080/increment -ContentType 'application/json' -Body '{"number":42}'
```

Ожидаемые ответы: `status: ok` и `result: 43`. Повторная отправка того же
числа вернёт HTTP 409. Если изменили `HTTP_PORT`, подставьте его в адрес.

### Настройки

| Переменная | Назначение |
| --- | --- |
| `PGDATABASE` | Имя базы данных; обязательно для Compose |
| `PGUSER` | Пользователь базы данных; обязательно для Compose |
| `PGPASSWORD` | Пароль базы данных; обязательно для Compose |
| `PGHOST`, `PGPORT` | Адрес PostgreSQL при отдельном запуске приложения; в Compose заданы `db:5432` |
| `MAX_NUMBER` | Максимальное допустимое входное число, по умолчанию `1000` |
| `HTTP_PORT` | Порт Nginx на компьютере, по умолчанию `8080` |
| `DATABASE_URL` | Необязательная строка подключения при отдельном запуске приложения; явно указанные в ней параметры имеют приоритет над `PG*` |

Файл `.env` не попадает в Git и контекст сборки Docker. В репозитории хранится
только [.env.example](03_high/.env.example) с примером настроек. Compose передаёт
`PGDATABASE`, `PGUSER` и `PGPASSWORD` также в контейнер PostgreSQL как
`POSTGRES_DB`, `POSTGRES_USER` и `POSTGRES_PASSWORD`. Раздельные переменные
позволяют использовать пароль с символами `@`, `:` и `/` без URL-кодирования.
В `.env` для Compose значение с `$` можно заключить в одинарные кавычки,
чтобы отключить подстановку переменных.

PostgreSQL сохраняет данные в volume `numbers_data`. Переменные `POSTGRES_*`
инициализируют базу только при первом запуске с пустым volume; изменение `.env`
не меняет пароль существующего пользователя или имя существующей базы.

### Отдельная сборка и передача образа

Из каталога `03_high`:

```powershell
docker build --target runtime -t achievement2-app:latest .
docker image save -o achievement2-app.tar achievement2-app:latest
```

Архив `achievement2-app.tar` можно передать преподавателю. Он содержит образ
приложения; для запуска всей системы нужны также `compose.yaml`, `nginx.conf`
и собственный `.env`, созданный из шаблона. На другом компьютере:

```powershell
docker image load -i achievement2-app.tar
docker compose up -d --no-build --wait
```

Если PostgreSQL уже доступен отдельно, образ можно запустить без Compose.
Пример для PostgreSQL на компьютере с Docker Desktop (база и пользователь
должны быть созданы заранее):

```powershell
$env:PGPASSWORD = 'your-database-password'
docker run --rm --name achievement2-app -p 127.0.0.1:8000:8000 --env PGHOST=host.docker.internal --env PGPORT=5432 --env PGDATABASE=numbers --env PGUSER=numbers --env PGPASSWORD --env MAX_NUMBER=1000 achievement2-app:latest
```

В этом случае API доступен на `http://localhost:8000`.

### Тесты и остановка

```powershell
docker compose -f compose.test.yaml up --build --abort-on-container-exit --exit-code-from tests
docker compose -f compose.test.yaml down
docker compose down
```

Тесты используют отдельный Compose-проект и временную базу в памяти, не затрагивая
данные основного приложения. `docker compose down` сохраняет основной volume.
Для просмотра логов: `docker compose logs app`.

## Развёртывание в Kubernetes

Манифесты Deployment, Service, Ingress и PostgreSQL для namespace `student-22`
находятся в [03_high/k8s](03_high/k8s/).
Пошаговая инструкция публикации образа, развёртывания и проверки через `curl`:
[Kubernetes README](03_high/k8s/README.md).

## Диаграмма компонентов

![Диаграмма компонентов](01_standard/components.svg)

## Диаграмма последовательностей

![Диаграмма последовательностей](02_medium/sequence.svg)

