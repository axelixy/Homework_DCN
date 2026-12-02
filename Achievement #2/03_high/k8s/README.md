# Ачивка №2 в Kubernetes: student-22

Публичный образ приложения: `docker.io/axelixy99/achievement2-app:1.0.0`.
Страница репозитория: https://hub.docker.com/r/axelixy99/achievement2-app.

Схема запроса:

```text
curl → общий Ingress-контроллер → Ingress → Service приложения → FastAPI → PostgreSQL
```

Общий Ingress-контроллер установит преподаватель. Здесь создаётся только
ресурс Ingress для приложения в `student-22`. Отдельный контроллер не нужен.
Поскольку в учебном кластере нет StorageClass, данные PostgreSQL сохраняются
в каталоге на `node-22`. Все создаваемые Kubernetes-ресурсы относятся к
`student-22`. Существующий `hello-world` продолжает работать.

## 1–3. Dockerfile, сборка и публичный registry

[Dockerfile](../Dockerfile) уже содержит runtime-образ FastAPI. Конфигурация
передаётся через окружение, креды не включены в образ.

Повторная сборка и публикация из каталога `Achievement #2/03_high` на компьютере
с Docker (для нового выпуска измените тег и в `deployment.yaml`):

```bash
docker login
docker buildx build --platform linux/amd64,linux/arm64 --target runtime -t docker.io/axelixy99/achievement2-app:1.0.0 --push .
```

Обе архитектуры нужны, потому что в кластере есть узлы amd64 и arm64.
Репозиторий Docker Hub должен быть Public: тогда Kubernetes сможет скачивать
образ без `imagePullSecrets`.

## 4. Манифесты

| Файл | Содержимое |
| --- | --- |
| `configmap.yaml` | Адрес БД, имя базы, порт и `MAX_NUMBER` |
| `postgres.yaml` | Deployment PostgreSQL и внутренний Service |
| `deployment.yaml` | Deployment приложения, ожидание PostgreSQL, проверки готовности |
| `service.yaml` | Внутренний Service приложения, порт 80 → 8000 |
| `ingress.yaml` | HTTP-маршрут для заголовка `Host: student-22.test` |
| `deploy.sh` | Создание Secret и применение манифестов в нужном порядке |

Ingress описывает правило маршрутизации, а общий контроллер обслуживает
запросы по этому правилу. Для работы нужен установленный
[Ingress-контроллер](https://kubernetes.io/docs/concepts/services-networking/ingress-controllers/).
Отдельный Nginx из Docker Compose здесь заменён общим Ingress-контроллером.

PostgreSQL закреплён за `node-22` через `nodeSelector`. Его `hostPath`:
`/var/lib/achievement2-student-22/postgres`. Данные сохраняются при пересоздании
Pod, но зависят от диска и доступности этого узла. Это учебная конфигурация;
для переноса базы между узлами нужно предоставленное администратором хранилище
и PVC. Не удаляйте Secret при сохранённой базе: новый пароль в Secret сам
по себе не изменит пароль уже созданного пользователя PostgreSQL.

## 5. Развёртывание на node-22

Команды выполняются в Bash на Ubuntu, где уже работает ваш `kubectl`.
Если репозитория ещё нет:

```bash
git clone https://github.com/axelixy/Homework_DCN.git
cd 'Homework_DCN/Achievement #2/03_high/k8s'
bash deploy.sh
```

Если репозиторий уже склонирован, сначала выполните `git pull --ff-only` из него,
затем перейдите в `Achievement #2/03_high/k8s` и выполните `bash deploy.sh`.

Скрипт проверит namespace `student-22`, создаст Secret со случайным паролем
(если его ещё нет), запустит базу и приложение и дождётся Deployment.
Он не выводит пароль. Учётные данные из Secret передаются контейнерам
PostgreSQL и приложения через переменные окружения.

Нужны права создавать эти ресурсы в `student-22`; политика кластера должна
разрешать `hostPath` для PostgreSQL. Если появится `Forbidden`, нужны права
от администратора, а не запуск команд через `sudo`.

## Подключение к контроллеру преподавателя

До установки общего контроллера приложение и база могут работать, но скрипт
не применяет Ingress. Когда преподаватель сообщит имя IngressClass, выполните:

```bash
kubectl get ingressclass
INGRESS_CLASS=имя-класса-от-преподавателя bash deploy.sh
```

Скрипт добавит `spec.ingressClassName` к манифесту и применит Ingress.
Уточните также адрес и порт контроллера, доступные через VPN. Это не обязательно
`172.16.2.61:80`. Если преподаватель выделяет доменные имена, замените
`student-22.test` в `ingress.yaml` на выделенное имя перед запуском скрипта.

## 6. Проверка curl через Ingress

После подключения Ingress укажите фактический HTTP-адрес контроллера
(при необходимости с портом) и используйте имя из `ingress.yaml`:

```bash
INGRESS_URL='http://АДРЕС-КОНТРОЛЛЕРА:ПОРТ'

curl -i -H 'Host: student-22.test' "$INGRESS_URL/health"

curl -i -H 'Host: student-22.test' -H 'Content-Type: application/json' \
  -d '{"number":42}' "$INGRESS_URL/increment"
```

Ожидается HTTP 200: `{"status":"ok"}` и `{"result":43}` соответственно.
Повторный запрос с числом 42 вернёт HTTP 409 и код `ALREADY_RECEIVED`.
Для следующей успешной проверки используйте новое число, например 43.

Чтобы передать команду другому человеку, подставьте фактический адрес вместо
`$INGRESS_URL`. Через VPN должны быть доступны адрес и порт контроллера.
Домен `student-22.test` не нужно добавлять в DNS или `/etc/hosts`: заголовок
`Host` выбирает нужный Ingress. Без правильного заголовка запрос может попасть
в маршрут по умолчанию вместо приложения.

Для проверки напрямую из узла кластера, в обход Ingress:

```bash
APP_IP=$(kubectl get service achievement2-app -n student-22 -o jsonpath='{.spec.clusterIP}')
curl -i "http://$APP_IP/health"
```

Если развёртывание не завершилось:

```bash
kubectl get pods -n student-22 -o wide
kubectl get events -n student-22 --sort-by=.lastTimestamp
kubectl logs -n student-22 deployment/achievement2-app -c app --tail=50
kubectl logs -n student-22 deployment/achievement2-postgres --tail=50
kubectl describe ingress achievement2-app -n student-22
```
