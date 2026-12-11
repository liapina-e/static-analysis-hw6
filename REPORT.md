# ДЗ 6. Статический анализ и CI - аналитическая часть

Фактическая часть - artifact `static-analysis-report` (файл `ci-report.md`) из GitHub Actions, тот же текст в Summary запуска.

## Итог

| шаг | до | после |
|---|---|---|
| black | 7 файлов на переформат + `AccountManager.py` не парсится | `11 files would be left unchanged`, код 0 |
| flake8 | 56 замечаний | пусто, код 0 |
| cognitive complexity | 4 метода > 7 | пусто, код 0 |
| pyrefly | 39 ошибок | `INFO 0 errors`, код 0 |
| vulture | 39 находок | пусто, код 0 |
| bandit | 12 находок (3 High, 6 Medium, 3 Low) | `No issues identified`, код 0 |
| pytest | 0 тестов, 4 ошибки импорта | `71 passed` |

Ключевая причина половины ошибок: в `AccountManager.py` у `def call_register` не было отступа, файл не парсился, и black, bandit и частично pyrefly с vulture его пропускали. После починки отступа вылезли ещё 4 замечания bandit (3xB101, B107) и несколько pyrefly - они тоже исправлены.

## 1. black

До: `1 file would fail to reformat` (AccountManager.py, `unindent does not match any outer indentation level`), 7 файлов на переформат.
Сделано: исправлен отступ, затем `black src`. Комментарии black не трогает.
После: `11 files would be left unchanged`.

## 2. flake8

До (56 строк, фрагмент):
```
src/ru/hse/Account.py:1:1: F401 'string' imported but unused
src/ru/hse/Account.py:15:13: F821 undefined name 'random'
src/ru/hse/Account.py:31:80: E501 line too long (81 > 79 characters)
src/ru/hse/client/AccountManager.py:117:75: E999 IndentationError: unindent does not match any outer indentation level
src/ru/hse/client/ApiClient.py:31:16: F821 undefined name 'timeout'
src/ru/hse/client/ApiClient.py:136:80: W292 no newline at end of file
```

| замечание | что сделано |
|---|---|
| E501 (почти все), E203 | конфликт с black: он режет по 88 и сам форматирует срезы как `string[ind + 1 :]`. Добавлен `.flake8` (см. ниже) |
| E999 IndentationError | исправлен отступ `call_register` |
| F821 `random` (Account.py:15) | был `import string` вместо `import random`; заменён на `import secrets` (см. B311) |
| F821 `timeout` (ApiClient.py:31) | отладочный `if timeout == -999: time.sleep("5")` - упал бы с NameError на первом успешном запросе, удалён |
| F401/F811 | удалены неиспользуемые `string`, `Union`, `javaobj`, `JavaInt`, `closing`, `urlencode`, `atexit`, `threading`, `collections`, `Dict`, повторный `Lock` |
| E225, E303, E305, W293, W292 | исправил black |

Конфиг `.flake8`:
```
[flake8]
max-line-length = 88
ignore = E121,E123,E126,E226,E24,E704,W503,W504,E203
```
Первые восемь кодов - дефолтный список `ignore` самого flake8, его пришлось выписать явно, потому что `ignore` в конфиге заменяет дефолт. `extend-ignore` в конфиге не подходит: в задании flake8 запускается с `--extend-ignore=CCR001`, и аргумент командной строки перекрыл бы значение из файла. Новое здесь только E203. Реальные проверки не отключены, конфиг лишь согласует flake8 с black - иначе шаги противоречили бы друг другу и повторный прогон ломался бы.

После: пусто, код 0.

## 3. flake8-cognitive-complexity (порог 7)

До:
```
src/ru/hse/Account.py:25:5: CCR001 Cognitive complexity is too high (11 > 7)
src/ru/hse/Account.py:49:5: CCR001 Cognitive complexity is too high (8 > 7)
src/ru/hse/Account.py:69:5: CCR001 Cognitive complexity is too high (9 > 7)
src/ru/hse/OperationResponse.py:56:5: CCR001 Cognitive complexity is too high (8 > 7)
```
В `AccountManager.py` после починки отступа превышений нет, его методы не рефакторились.

- Три метода `Account` различались только набором кодов в длинной цепочке `elif`. Цепочка вынесена в общий `_check_response(response, errors, body_codes)`, где `errors` - словарь «код -> ответ», свой у каждого метода. Поведение сохранено: `withdraw` обрабатывает `INCORRECT_SESSION` и `NO_MONEY`, `deposit` на `INCORRECT_SESSION` по-прежнему отдаёт `INCORRECT_RESPONSE`, `get_balance` создаёт новый `OperationResponse`, а не берёт готовый. Заодно убран недостижимый `return 42`.
- В `from_string` разбор режима вынесен в `_parse_body`, сама логика с `find` и срезами не менялась; при неизвестном режиме возвращается `None` и работает старая ветка. Убран `elif False: return 42`.

После: пусто.

## 4. pyrefly

Конфиг `pyrefly.toml` из архива не менялся.

До: `INFO 39 errors`. Из них 27 (parse-error, missing-attribute, bad-return в `AccountManager` и `Client`) - следствие сломанного отступа.

| ошибка | исправление |
|---|---|
| `unknown-name random`, `unsupported-operation list[None]` | импорт `secrets` + аннотация `self._private_key: list[Optional[str]]` |
| `not-callable sb()` | реальный баг: `str(response)` с телом падал с TypeError. Теперь `return sb` |
| `bad-function-definition helper_function` | метод без `self`, не вызывается, после `return` недостижимый `print` - удалён |
| `bad-argument-count` x2, `missing-argument`/`unexpected-keyword` x3 | `OperationException` принимает один `OperationResponse`, а вызывался с двумя аргументами и с `code=`/`body=`. Обёрнуто в `OperationResponse(...)` |
| `bad-argument-type str \| None` x2 | `get_encoded_password` возвращал `Optional[str]`; теперь `str` (для пустого - `""`) |
| `bad-argument-type Unknown \| None` | сессия шла в `logout` без проверки; сохраняется в `session` и проверяется `is None` |
| `bad-index Collection` x3 | `get_exceptions` объявлен как `Collection`, а `Client` делает срез. Метод и так возвращает `list(...)`, аннотация исправлена на `list[OperationException]` |
| `unknown-name timeout`, `bad-argument-type time.sleep("5")` | удалён отладочный код |
| `bad-override-param-name` | параметр `deposit` переименован в `balance`, как в интерфейсе `IAccountDataSource` |

`# type: ignore` не использовался. После: `INFO 0 errors`.

## 5. vulture

До (39 строк, фрагмент):
```
src/ru/hse/Account.py:60: unreachable code after 'return' (100% confidence)
src/ru/hse/OperationResponse.py:70: unsatisfiable 'if' condition (100% confidence)
src/ru/hse/OperationResponse.py:117: unreachable code after 'return' (100% confidence)
src/ru/hse/client/ApiClient.py:93: unused method 'ping_server' (60% confidence)
src/ru/hse/client/ApiClient.py:96: unused variable 'retry_count' (100% confidence)
src/ru/hse/IAuthorizationSource.py:20: unused variable 'retry_count' (100% confidence)
```

**src, реально мёртвое (удалено):** `return 42` в `deposit`, `print` после `return` в `helper_function`, сам `helper_function`, `elif False: return 42`, метод `ping_server` (не вызывался, плюс `shell=True`), неиспользуемые импорты.

**Ложные из-за нераспарсенного файла:** `Account`, `get_login`, `get_active_session`, `init_data_storage` - используются в `AccountManager.py`. Ушли после починки отступа. `Optional` в `Account.py` использовался только в строковой аннотации, которую vulture не читает.

**`retry_count` (100%)** - параметр `ping` не использовался, теперь это число попыток.

**Белый список `vulture_whitelist.py`** (всё 60%, то есть ложные):
- `Client` и `Client.get_account_manager` - публичная точка входа библиотеки, используется тестами и пользователем, внутри `src` не вызывается (у `get_account_manager` в коде так и написано, что он для тестов);
- `IAuthorizationSource.ping` - абстрактный метод интерфейса, часть контракта;
- 8 готовых ответов `OperationResponse` (`ACCOUNT_MANAGER_RESPONSE`, `SUCCEED_RESPONSE` и др.) - публичные константы класса, набор повторяет Java-версию.

Удалять их неправильно, поэтому они в белом списке, а не вырезаны из кода. После: пусто.

**tests (дополнительно), 117 находок:**

| находка | кол-во | вердикт |
|---|---|---|
| `return_value` / `side_effect` | 83 | ложное: настройка моков, их читает сам `unittest.mock` |
| `server_for_tests` | 1 | ложное: pytest-фикстура с `autouse=True` |
| `encoded_password` / `encodedIncorrect` / `manager` | 32 | реальный мёртвый код, остался от переноса тестов с Java |
| `activeSession` | 1 | реальная ошибка теста: `TestServerlessClientIntegrationAuth.py:148` пишет поле в Java-стиле вместо `active_session`. Тест проходит, потому что проверяет logout аккаунта, которого нет в кэше |

Тесты нужно было проанализировать, а не чистить, поэтому мёртвые переменные в них оставлены.

## 6. bandit

До - 12 находок:
```
    Total issues (by severity):
        Undefined: 0
        Low: 3
        Medium: 6
        High: 3
```
B602 x2 (shell=True), B501 (verify=False), B113 x6 (requests без таймаута), B404, B403 (pickle), B311 (random).

| id | исправление |
|---|---|
| B602 High x2 | `subprocess.Popen(f"ping -c 1 {host}", shell=True)` - command injection через `host`. `ping_server` удалён, `ping` переписан на `socket.create_connection((host, port))` с таймаутом и `retry_count` попытками. Без subprocess не нужен `# nosec`, и работает одинаково на Linux и Windows |
| B501 High | убран `verify=False` в `deposit` |
| B113 Medium x6 | во все `requests.post` добавлен `timeout=TIMEOUT` (10 с) |
| B404 Low | ушёл вместе с subprocess |
| B403 Low | `pickle.dumps` в `_response_to_string` заменён на `json.dumps(obj, default=str)`: строка так же получается для любого объекта, а опасный `pickle.loads` больше не тянется. Формат не сломан - обратно читает `javaobj` |
| B311 Low | ключ генерировался через `random.Random(hash(login))`, то есть воспроизводим по логину. Заменено на `secrets.SystemRandom()`, остальной код генерации не менялся |
| B101 Low x3 | `assert self.server_auth_data is not None` вырезается при `python -O`. Заменено на `if ... is None: raise OperationException(...)`, pyrefly тип сужает так же |
| B107 Low | убран дефолт `password: str = ""` |

`# nosec` не использовался. После: `No issues identified`.

**tests (дополнительно), 182 находки** - все ложные: B101 assert_used (142, в pytest assert и есть проверка), B105 hardcoded_password (33, тестовые пароли), B311 (2, `randint` для уникального логина), B404/B603/B607 (3, `java -jar` запускается списком аргументов без shell, аргументы константные). B110 try_except_pass (2) формально допустим - это teardown фикстуры, где нельзя ронять тесты, но лучше ловить конкретные исключения.

## 7. pytest

До:
```
E   IndentationError: unindent does not match any outer indentation level
ERROR tests/ru/hse/client/TestServerClientSystem.py
ERROR tests/ru/hse/client/TestServerlessAccountManagerAuth.py
ERROR tests/ru/hse/client/TestServerlessClientIntegrationAuth.py
ERROR tests/ru/hse/client/TestServerlessClientIntegrationData.py
!!!!!!!!!!!!!!!!!!! Interrupted: 4 errors during collection !!!!!!!!!!!!!!!!!!!!
4 errors in 0.31s
```

Отдельно нашлась ошибка не от анализаторов: на чистой базе сервер (HSQLDB, `GENERATED BY DEFAULT AS IDENTITY`) выдаёт первой сессии id = 0, а клиент проверял её на истинность (`if answer and ...`, `if not account.get_active_session()`) и считал нулевую сессию отсутствующей - регистрация возвращала `INCORRECT RESPONCE[SUCCEED[0]]`. В CI база всегда чистая, так что тест падал бы каждый раз. Исправлено: `isinstance(answer, int)` без `answer and`, `if session is None`, и в `TestServerClientSystem.py` два `assert account.active_session` заменены на `is not None`.

Ещё фикстура ждёт открытия порта 7000, но Javalin открывает порт раньше, чем регистрирует маршруты, из-за чего первый запрос иногда получает 404. Тесты не менялись: в фикстуре уже есть режим с внешним сервером через `SERVER_URL`, и в workflow сервер поднимается отдельным шагом, который ждёт ответа 200 от `POST /login`.

После: `71 passed`.

## CI

`.github/workflows/static-analysis.yml` запускается на push и pull_request, ставит зависимости и выполняет 6 проверок по порядку + pytest. `ci/check.sh` пишет вывод каждого шага в `report.md` и возвращает исходный код возврата, поэтому шаг падает честно. `|| true` и `continue-on-error` не используются. Версии анализаторов зафиксированы в `requirements-dev.txt`; там же `types-requests`, иначе pyrefly выдаёт warning про отсутствие стабов. Python 3.12 (в коде `match`), Java 17 (jar собран под неё).

Повторный прогон не ломается: black применялся последним ко всему коду, а flake8 согласован с его форматированием через `.flake8`, поэтому после правок поздних шагов ранние проверки по-прежнему дают код 0. Все 6 шагов цепочки плюс pytest отрабатывают последовательно с кодом возврата 0.