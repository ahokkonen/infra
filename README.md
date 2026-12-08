# infra — домен, хостинг и правила для наших приложений

Общее место: что где живёт, куда что прописывать и как подключить новое приложение.
Перед любой работой с доменом, DNS, Azure или входом через Entra ID сначала смотрите сюда,
а после изменений обновляйте этот файл.

## Домен `ahokkonen.dev`

| Что | Значение |
|---|---|
| Регистратор | Cloudflare Registrar, автопродление включено (~$12.20/год), оплачен до 8.12.2027 |
| DNS | Cloudflare, zone id `e2fc2b91427c136bcb86c318ef9a3e1e` |
| HTTPS | Обязателен: зона `.dev` открывается только по HTTPS |
| Почта | Не используется. Стоит защита от подделки: `MX 0 .`, `TXT v=spf1 -all`, `_dmarc TXT v=DMARC1; p=reject;` |
| Корень и `www` | Пока пустые. Позже: стартовая страница или перенаправление на `hub` |

Правило: **одно приложение — один поддомен**, `<app>.ahokkonen.dev`.
Короткое английское имя в нижнем регистре, без цифр и окружений в имени.
Для тестовой копии: `<app>-test.ahokkonen.dev`.

### Реестр поддоменов

Добавляя или удаляя поддомен, правьте эту таблицу в том же коммите.

| Поддомен | Приложение | Куда смотрит | Где | Репозиторий |
|---|---|---|---|---|
| `house` | Домовая книга | `CNAME house-ledger-8b4df4.azurewebsites.net` (+ `TXT asuid.house`) | Azure Functions, `rg-antec-house-ledger` | `ahokkonen/house-ledger` |
| `hub` | (зарезервирован) | — | — | — |

## Azure

| Что | Значение |
|---|---|
| Тенант | `d8c680b2-4cc5-4960-9e9c-4684912315ce` |
| Подписка | **Antec Solutions** `e2c49806-c8e1-4a67-a042-82199d34f46d` |
| Регион | `swedencentral` |
| Группа ресурсов | `rg-antec-<app>`, одна на приложение |
| Пользователи | Антон и Олеся. В тенанте оба; у каждого приложения вход только для назначенных |

### Обязательные теги

Политика подписки *Antech Solutions Policy Initiative* требует 4 тега **на группе ресурсов**
(иначе её не создать), а ресурсы наследуют их от группы:

```
ApplicationName=<ИмяПриложения>  Customer=Antec Solutions  Environment=prod  Owner=Anton Hokkonen
```

С az CLI значения с пробелами передавайте отдельными аргументами:
`az group create ... --tags "ApplicationName=X" "Customer=Antec Solutions" "Environment=prod" "Owner=Anton Hokkonen"`.

### Вход (Entra ID)

- Своя регистрация приложения на каждый проект, только этот тенант (`AzureADMyOrg`).
- `appRoleAssignmentRequired=true`, пользователей назначаем явно.
- **Согласие администратора на весь тенант** для `openid profile email offline_access`
  (oauth2PermissionGrant с `consentType=AllPrincipals`). Обычные пользователи в тенанте не могут
  дать согласие сами и видят «Need admin approval». Пример: функция `register_app` в `house-ledger/deploy.sh`.
- В **Redirect URIs** должны быть все адреса приложения:
  `https://<app>.ahokkonen.dev/.auth/login/aad/callback` и `https://<имя>.azurewebsites.net/...`.

### Выкладка из GitHub

- GitHub Actions + `azure/login` по OIDC, без паролей и секретов в репозитории.
- Отдельная регистрация «<App> deploy (GitHub)» с ролью Contributor на группу ресурсов.
- **Federated credential нужен в двух форматах subject**, GitHub сейчас выдаёт новый, с числовыми id:
  - `repo:ahokkonen/<repo>:environment:production`
  - `repo:ahokkonen@9828654/<repo>@<repo-id>:environment:production` (id: `gh api repos/ahokkonen/<repo> -q .id`)
- Не секретные id (клиент, тенант, подписка, имя ресурса) можно держать прямо в workflow
  как значения по умолчанию: репозитории приватные.

## Как подключить приложение к `<app>.ahokkonen.dev`

### Azure App Service / Functions (так сделан `house`)

1. Узнать проверочный id: `az resource show -g <rg> -n <site> --resource-type Microsoft.Web/sites --query properties.customDomainVerificationId -o tsv`
2. DNS (скрипт ниже):
   ```
   scripts/cf-dns.sh set CNAME <app> <site>.azurewebsites.net
   scripts/cf-dns.sh set TXT asuid.<app> <verification-id>
   ```
   CNAME **без прокси Cloudflare** (серое облачко), иначе Azure не выпустит сертификат.
3. Привязать: `az functionapp config hostname add -g <rg> -n <site> --hostname <app>.ahokkonen.dev`
   (для веб-приложения: `az webapp config hostname add --webapp-name ...`).
4. Сертификат (бесплатный, Azure продлевает сам): `az functionapp config ssl create -g <rg> -n <site> --hostname <app>.ahokkonen.dev`.
   Выпуск занимает 1–5 минут. Если сайт со «site scoped certificates» (Flex Consumption),
   сертификат лежит в `sites/<site>/certificates`; найти thumbprint:
   `az rest --method GET --uri "https://management.azure.com/<site-id>/certificates?api-version=2025-05-01"`.
5. Привязать сертификат: `az functionapp config ssl bind -g <rg> -n <site> --certificate-thumbprint <t> --ssl-type SNI`.
6. Добавить `https://<app>.ahokkonen.dev/.auth/login/aad/callback` в Redirect URIs регистрации Entra ID.
7. Обновить таблицу «Реестр поддоменов».

### Azure Static Web Apps

1. `scripts/cf-dns.sh set CNAME <app> <name>.azurestaticapps.net` (без прокси).
2. `az staticwebapp hostname set -n <name> --hostname <app>.ahokkonen.dev`, сертификат Azure выпустит сам.

### Cloudflare Pages / Workers

Подключается в самом Cloudflare (Custom domains проекта), DNS-запись создаётся автоматически.

## Доступ к Cloudflare

Токен **«Edit zone DNS»**, права только на DNS зоны `ahokkonen.dev`: ни регистратором, ни другими настройками
он управлять не может. Токен никогда не кладём в репозиторий, переменные GitHub или чат.

| Где | Как хранится |
|---|---|
| Облачные сессии Claude Code | Network secret для `api.cloudflare.com` в окружении **Default**. Прокси сам подставляет его в запросы; переменной окружения нет |
| Mac | Связка ключей macOS: `security add-generic-password -a "$USER" -s cloudflare-dns-ahokkonen-dev -w` (спросит токен). `scripts/cf-dns.sh` берёт его оттуда сам |

Новый токен: Cloudflare → My Profile → API Tokens → Create Token → шаблон *Edit zone DNS*,
Zone Resources: *Include → Specific zone → ahokkonen.dev*. Старый токен там же можно отозвать (Roll/Delete).

## Скрипт `scripts/cf-dns.sh`

```
scripts/cf-dns.sh list                         # все записи зоны
scripts/cf-dns.sh set CNAME house target.net   # создать или обновить (CNAME без прокси)
scripts/cf-dns.sh set TXT asuid.house <value>
scripts/cf-dns.sh rm TXT asuid.house           # удалить
```

Имя можно писать коротко (`house`) или полностью (`house.ahokkonen.dev`), `@` означает корень.
