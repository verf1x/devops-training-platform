# Что перенять у существующих платформ для первой лаборатории

Сравнение по исходникам и документации на 1 декабря 2026 г. [Issue #12][issue] · [Платформы в концепции][concept-1] · [Этапы разработки][concept-14]

## Что взять и когда

| Платформа | Что взять | Наш этап |
| --- | --- | --- |
| [SadServers][sad-saint] | Короткое условие с симптомом и проверяемой целью. Подготовленный образ с неисправностью. | **1** — формат задачи. **2** — стартовый образ ВМ. |
| [SnowOps Labs][snow-schema] | `start` сообщает, когда можно подключаться. `check` проверяет, что сервис записал лог после нового запроса. Позже скрипт создаёт сбой, а ученик диагностирует его по алерту, графикам и логам. | **1** — запуск и `check`. **4** — выбран запуск с живыми метриками. |
| [Educates][edu-architecture] | Ученик завершает работу командой `stop`. Она удаляет контейнеры, сеть и временные тома лаборатории. Скачанные образы остаются для повторного запуска. | **1** — `stop` согласован. Удалённые сессии — по [#25][remote-issue]. |
| [DevOps Labs][dev-checker] | Показывать, какое условие не выполнено или почему сломалась сама проверка. | **1** — вывод `check`. |
| [Killercoda][killer-creators] | Хранить условие, подготовку и проверки в одной папке задания. | **3** — шаблон пакета для генерации. |
| [Instruqt][instruqt-lifecycle] | Вход в следующий тикет с подготовленным состоянием. | **5** — связанные тикеты. |
| [iximiuz Labs][ix-building] | В `README.md` описать, что нужно починить. В конфигурации рядом указать, какие сервисы, сети и диски поднимет `start`. | **4** — согласовано для составных топологий. |
| [Labtainers][labtainers-designer] | В задаче с API и БД отправить запрос от клиента и убедиться, что запись появилась в базе. | **4** — согласована сквозная проверка. |

**Этап 1.** Собрать самостоятельный Compose-пакет с входом из PowerShell и Bash. `check` отправляет запрос и ищет его запись в логе. Ожидаемый результат до исправления — отказ, после исправления — успех, после `reset` — снова отказ. [Первая лаборатория][first-lab] · [Концепция MVP][concept-15]

### Пример этапа 4 — инцидент с API и БД

- `start` поднимает локальный Compose-проект с клиентом, API, БД, Prometheus и Grafana. После успешных `healthcheck` клиент регулярно отправляет запросы на запись через API. Перед сбоем скрипт ждёт несколько сборов метрик, на которых видны успешные запросы и нулевая доля HTTP 5xx. [Порядок запуска Compose][compose-startup] · [Интервалы сбора Prometheus][prom-scrape]
- Скрипт отсоединяет API только от выделенной сети БД. Клиент по-прежнему обращается к API, Prometheus опрашивает `/metrics`, а Grafana читает данные из Prometheus. Запросы записи завершаются HTTP 5xx после короткого таймаута обращения к БД. [Сети Compose][compose-networks] · [Отключение от выбранной сети][compose-network-disconnect]
- Prometheus собирает счётчики запросов записи по классу HTTP-ответа, начиная с нуля. Grafana строит графики интенсивности запросов и доли HTTP 5xx через `rate()`. Правило Prometheus переходит в `firing`, когда доля 5xx держится выше порога заданное время. Grafana показывает состояние правила по ряду `ALERTS`. [Счётчики и доля ошибок][prom-instrumentation] · [Функция `rate()`][prom-rate] · [Правила и состояния алертов Prometheus][prom-alerting-rules]
- Правило Prometheus хранится в YAML. Grafana читает конфигурацию источника данных и путь к дашборду из YAML, описание дашборда с постоянным UID — из JSON. HTTP API Grafana можно использовать для дополнительной автоматизации настройки. [Конфигурация Grafana][grafana-provisioning] · [HTTP API Grafana][grafana-http-api]
- `start` ждёт до заданного таймаута, пока запросы к Prometheus покажут рост 5xx после начала сбоя и ряд `ALERTS{alertstate="firing"}` для нужного правила. При успехе `start` печатает локальную ссылку на дашборд Grafana, при таймауте сообщает, какой сигнал не появился. [HTTP API Prometheus][prom-http-api] · [Постоянные ссылки на дашборды][grafana-provisioning]
- Ученик сверяет алерт и графики с логами API, восстанавливает связь и запускает `check`. Проверка отправляет новый запрос от клиента и подтверждает появление соответствующей записи в БД. Ученик наблюдает, как доля ошибок возвращается к исходному уровню и алерт закрывается. Если Grafana не открывается, для разбора можно использовать снимки с тестового прогона. [Проверки по узлам в Labtainers][labtainers-designer] · [Просмотр состояния алерта][grafana-alert-state]

## Кандидаты

### SnowOps Labs

- **Что закрывает и что перенять.** Локальные сценарии эксплуатации Kubernetes, воспроизводимые неисправности, подсказки, проверки живого состояния и оценку времени восстановления. В YAML описываются цель и проверки типов HTTP, kubectl, PromQL и скрипт. В нашем примере `start` подтверждает, что контейнер доступен и с задачей уже можно работать. `check` подтверждает результат ремонта новым запросом к сервису. [README][snow-readme] · [Схема и тесты][snow-schema] · [Контракт среды запуска][snow-runtime]
- **Что проверить перед переносом.** Можно рассмотреть код из `src/pkg/checks` и адаптеры среды запуска по Apache-2.0. Для выбранных файлов проверить зависимости и условия сохранения `LICENSE`, уведомлений `NOTICE` и обозначения изменений. У Helm-чартов, утилит и образов свои лицензии, на марки и логотип распространяются отдельные условия. [Пакет проверок][snow-checks] · [LICENSE][snow-license] · [NOTICE][snow-notice]
- **Когда писать своё.** Для единственной HTTP-проверки, связанной с записью лога, выигрыш от движка появится только при нескольких повторяющихся типах проверок. Штатный путь SnowOps на Windows выполняется внутри WSL2, а поставляемые профили поднимают Kubernetes или подключаются к нему. Если заимствование требует этих профилей или переноса всей схемы, оставить свой Compose-пакет. Вернуться к адаптерам при первой отдельной Kubernetes-лаборатории. [Руководство для Windows][snow-wsl] · [Контракт среды запуска][snow-runtime]

### Educates

- **Что закрывает и что перенять.** На Kubernetes предоставляет отдельные сессии, браузерный терминал, редактор, портал и REST API. Среда может включать namespace с RBAC и квотами, виртуальный кластер или ВМ при наличии соответствующего оператора. Отдельный воркшоп запускается прямо на Docker через CLI без Kubernetes. Из кода этого режима полезна привязка удаления к Compose-проекту и обработка уже удалённых ресурсов. Test examiner даёт пример проверки с аргументами, таймаутом и повторными попытками. [README][edu-readme] · [Локальный запуск][edu-local] · [Запуск Docker-воркшопа][edu-up] · [Удаление Docker-воркшопа][edu-down] · [Примеры test examiner][edu-example]
- **Что проверить перед переносом.** Код репозитория опубликован под Apache-2.0 с `NOTICE`. Для проверки как компонента изучить `examiner.ts`, его зависимость от Express и конфигурации workshop gateway, а также состав нужного образа. Для иных воркшопов и образов проверить права в репозитории каждого конкретного материала. При появлении задачи выдачи удалённых сессий рассмотреть session manager и портал в составе Educates. [LICENSE][edu-license] · [NOTICE][edu-notice] · [Код test examiner][edu-examiner] · [Обработчик сессий][edu-session]
- **Когда писать своё.** Путь без Kubernetes разворачивает окружение Educates с браузерным интерфейсом воркшопа. Флаг CLI может отключить автоматическое открытие браузера. Документированный CLI на Windows работает через WSL. Если для одного локального `check` нужно подключать gateway или отдельный CLI с этим маршрутом на Windows, использовать свой скрипт. Повторно оценить Educates при подтверждённой потребности в параллельных удалённых сессиях. [Локальный запуск и требования][edu-local] · [Загрузка CLI по ОС][edu-downloads] · [Код запуска Docker-воркшопа][edu-up] · [Удалённый запуск в планах][remote-issue]

### SadServers

- **Что закрывает и что перенять.** Короткие открытые задачи по диагностике Linux на удалённых временных ВМ. Ученик получает симптомы и проверяемую цель, а способ диагностики выбирает сам. Например, в Saint John результат проверяют по изменению размера лога за интервал. Для первой лаборатории переносится принцип проверки поведения сервиса во времени. Терминальный клиент SadServers тоже управляет удалённой ВМ. [Архитектура сервиса][sad-readme] · [Условие и тест Saint John][sad-saint] · [Документация CLI/TUI][sad-cli]
- **Что проверить перед переносом и когда писать своё.** В публичном репозитории есть условия и `check.sh`, а у отдельных задач есть Dockerfile, Ansible и Packer. Серверный код владелец оставляет закрытым, явной лицензии на файлы исследованного дерева обнаружить не удалось. FAQ и условия сервиса указывают, что перенос заданий, проверок и конфигураций требует разрешения. Пока отсутствует разрешение на конкретные файлы, писать своё условие, неисправность и проверку. [Каталог сценариев][sad-scenarios] · [Файлы Saint John][sad-saint-tree] · [README, Code License][sad-license] · [FAQ о правах][sad-faq] · [Условия сервиса § 4][sad-terms]

### Killercoda

- **Что закрывает и что перенять.** Управляемые окружения Ubuntu и Kubernetes, публикация задания из Git, `index.json` для связи Markdown, скриптов подготовки и проверок этапов. Проверка запускается по запросу ученика и считает код возврата 0 успехом. В наш пакет имеет смысл взять хранение условия рядом со сценарием и подготовкой окружения. [Руководство автора][killer-creators] · [Минимальный пример проверки][killer-verify] · [Пример подготовки][killer-setup]
- **Что проверить перед переносом и когда писать своё.** В конкретном репозитории официальных примеров явной лицензии в проверенном дереве не найдено. Источники подтверждают формат сценариев для хостинга Killercoda. Исходник пригодного локального раннера и права на заимствование примеров не подтверждены. Если нужен запуск в своём терминале и один итоговый `check`, достаточно собственного Markdown и Compose. Перед переносом отдельного сценария искать лицензию его автора. [Дерево примеров][killer-tree] · [Руководство автора][killer-creators]

### iximiuz Labs

- **Что закрывает и что перенять.** Удалённые изолированные среды из нескольких Firecracker microVM с отдельными дисками, сетевыми интерфейсами и ресурсами. В автоматических проверках задания могут зависеть от результатов других проверок. Для будущих составных лабораторий полезно отделение описания топологии от пользовательского условия и подготовки машин. [Описание сервиса][ix-about] · [Состав песочницы][ix-building] · [Пример задания с проверками][ix-sample]
- **Что проверить перед переносом и когда писать своё.** Apache-2.0 подтверждена для клиента `labctl` и отдельно для каталога `playgrounds/` с исходниками сред. Клиент управляет удалёнными песочницами. Публичные материалы и условия доступа к платформе имеют собственный режим, права на конкретный учебный материал проверяются у автора. Для локального запуска одного контейнера выбрать свой пакет. Позже можно рассмотреть конкретный Dockerfile базового образа из `playgrounds/`, если его слои, файлы и условия распространения подходят выбранному окружению. [Клиент `labctl`][ix-cli] · [Лицензия клиента][ix-cli-license] · [Лицензия `playgrounds/`][ix-playgrounds-license] · [Условия сервиса § 4.2 и § 9][ix-terms]

### Labtainers

- **Что закрывает и что перенять.** Локальные учебные сети из нескольких контейнеров, индивидуальные параметры задания, проверки для ученика и автоматическая оценка результатов преподавателем. Для многоузловых случаев полезно держать описание сети отдельно от критериев проверки и забирать подтверждения из нужного узла. [README][labtainers-readme] · [Руководство автора][labtainers-designer] · [Код `checkwork`][labtainers-checkwork] · [Конфигурации одной лаборатории][labtainers-example]
- **Что проверить перед переносом и когда писать своё.** `docs/license.md` описывает код NPS как общественное достояние в США и указывает условия сохранения уведомлений при распространении. Сторонние пакеты и отдельные производные задания, включая материалы SEED, имеют собственные условия. Проверить происхождение каждого файла и состав образов. Основной документированный запуск — Docker в Linux или готовая ВМ. Режим Docker Desktop для macOS и Windows помечен экспериментальным, использует браузерный VNC и привилегированные контейнеры. Для первого сервиса собственный Compose-пакет избавляет от этой обвязки. Возвращаться к компоненту оценки, когда несколько узлов и ручная сборка отчёта станут повторяющейся задачей. [Условия распространения][labtainers-license] · [README и примечания о поддержке][labtainers-readme] · [Headless-режим][labtainers-headless]

### Instruqt

- **Что закрывает и что перенять.** Коммерческий хостинг лабораторий с контейнерами, ВМ, Kubernetes, временными облачными аккаунтами и импортом Terraform-модулей для управляемых ресурсов. Для связанных заданий полезна идея получать стартовое состояние без ручного прохождения предыдущих шагов. [Каталог возможностей][instruqt-product] · [Облачные аккаунты][instruqt-cloud] · [Ресурсы Terraform][instruqt-terraform] · [Жизненный цикл][instruqt-lifecycle] · [Связанные задания][linked-labs-issue]
- **Что проверить перед переносом и когда писать своё.** В публичном репозитории CLI опубликованы релизы и обвязка CI. В проверенном примере `track-rsync-intro` файл `LICENSE` сохраняет все права за Instruqt. Условия сервиса отдельно регулируют права на саму платформу и контент её авторов. Для отдельного модуля или сценария нужна лицензия именно его репозитория. Штатный прогон связан с облачным сервисом и доступом к нему, поэтому для локального пакета реализовать цикл проверки своим скриптом. [Репозиторий CLI][instruqt-cli] · [Лицензия примера][instruqt-license] · [Условия сервиса § 4 и § 7][instruqt-terms] · [Тест трека][instruqt-commands]

### DevOps Labs (brixdorf/devops-labs)

- **Что закрывает и что перенять.** Локальное приложение на Docker Compose с каталогом, терминалом в браузере, отдельными контейнерами лабораторий и проверкой состояния. Для каждого задания хранятся условие, начальная подготовка, проверка и эталонное решение. Авторский самотест проверяет отказ до решения и успех после. Код результата отличает невыполненное требование от сбоя проверяющего скрипта. По среде запуска и способу проверки это ближайший образец для этапа 1. [README][dev-readme] · [Формат лаборатории][dev-author] · [Код самотеста][dev-selftest] · [Код обработки результата][dev-checker]
- **Что проверить перед переносом и когда писать своё.** У репозитория MIT с обязательным сохранением уведомления при распространении соответствующих частей. У иконок, шрифтов, образов и пакетов проверяются отдельные условия. Рассмотреть отдельные функции из `labs/_lib/labcheck.py`, если они сокращают несколько похожих проверок и работают внутри учебного контейнера без серверного приложения. При одном предикате проще написать его самостоятельно. Полный сервер требует Node.js, браузерного клиента и доступа к Docker socket, а самотест зависит от API этого сервера. [LICENSE][dev-license] · [Условия для ассетов][dev-readme] · [Python-функции проверок][dev-check-lib] · [Решения по архитектуре][dev-decisions] · [Compose][dev-compose]

## Условия для повторной оценки

Готовый компонент имеет смысл проверить на прототипе, если появилась повторяющаяся задача, которую он закрывает сам по себе. До включения в пакет нужно установить источник и ревизию конкретных файлов, условия для кода, материалов и зависимостей и стоимость сопровождения. Для этапа 1 прототип должен пройти тот же `start → check → исправление → check → reset → check → stop` через штатные точки входа на выбранных конфигурациях. Если он добавляет отдельную службу, кластер, браузер, вход в облако или дублирует проверку для двух оболочек, проще сохранить собственную реализацию. [Первая контейнерная лаборатория][first-lab] · [Проверка конфигураций ОС][os-issue]

В дальнейшем тот же цикл должен работать и для короткой задачи по диагностике, и для рабочего инцидента с несколькими сервисами. Даже в серии связанных тикетов каждый тикет можно будет запустить отдельно с известным стартовым состоянием. [Концепция § 9–10][concept-9] · [Связанные задания][linked-labs-issue]

Справочник § 17 пригодится в связанных задачах. Incus, k3d, kind, профилирование K3s и containerlab относятся к средам запуска и топологиям. Провайдер Incus, OpenTofu и Molecule — к подготовке и тестированию инфраструктуры. Testinfra и Goss пригодятся для оценки повторяющихся проверок. Codex SDK и CLI относятся к подготовке пакетов, Firecracker — к удалённой изоляции, документация WSL — к настройке Windows. Выбор общего формата пакета, общей команды запуска, подробного оценивания и удалённых сессий имеет смысл проверять по требованиям соответствующих задач. [Справочник § 17][concept-17] · [Формат пакета][package-issue] · [Общая команда запуска][cli-issue] · [Оценивание][grading-issue] · [Удалённый запуск][remote-issue]

[issue]: https://github.com/verf1x/devops-training-platform/issues/12
[concept-1]: https://github.com/verf1x/devops-training-platform/blob/e3fee67486d3b335b324d16f94df9cc53023efc5/docs/devops-training-platform.md#L32
[concept-9]: https://github.com/verf1x/devops-training-platform/blob/e3fee67486d3b335b324d16f94df9cc53023efc5/docs/devops-training-platform.md#L541
[concept-14]: https://github.com/verf1x/devops-training-platform/blob/e3fee67486d3b335b324d16f94df9cc53023efc5/docs/devops-training-platform.md#L800
[concept-15]: https://github.com/verf1x/devops-training-platform/blob/e3fee67486d3b335b324d16f94df9cc53023efc5/docs/devops-training-platform.md#L850
[concept-17]: https://github.com/verf1x/devops-training-platform/blob/e3fee67486d3b335b324d16f94df9cc53023efc5/docs/devops-training-platform.md#L912
[first-lab]: https://github.com/verf1x/devops-training-platform/issues/5
[linked-labs-issue]: https://github.com/verf1x/devops-training-platform/issues/11
[os-issue]: https://github.com/verf1x/devops-training-platform/issues/13
[package-issue]: https://github.com/verf1x/devops-training-platform/issues/15
[grading-issue]: https://github.com/verf1x/devops-training-platform/issues/18
[cli-issue]: https://github.com/verf1x/devops-training-platform/issues/22
[remote-issue]: https://github.com/verf1x/devops-training-platform/issues/25
[compose-startup]: https://docs.docker.com/compose/how-tos/startup-order/
[compose-networks]: https://docs.docker.com/compose/how-tos/networking/#specify-custom-networks
[compose-network-disconnect]: https://docs.docker.com/reference/cli/docker/network/disconnect/
[prom-scrape]: https://prometheus.io/docs/prometheus/latest/configuration/configuration/#scrape_config
[prom-instrumentation]: https://prometheus.io/docs/practices/instrumentation/#failures
[prom-rate]: https://prometheus.io/docs/prometheus/latest/querying/functions/#rate
[prom-http-api]: https://prometheus.io/docs/prometheus/latest/querying/api/#instant-queries
[prom-alerting-rules]: https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/
[grafana-provisioning]: https://grafana.com/docs/grafana/latest/administration/provisioning/
[grafana-http-api]: https://grafana.com/docs/grafana/latest/developer-resources/api-reference/http-api/
[grafana-alert-state]: https://grafana.com/docs/grafana/latest/alerting/monitor-status/view-alert-state/
[snow-readme]: https://github.com/snowops-oss/snowopslabs/blob/43184a899d1eac50788fae5429cd8d110b6d5a58/README.md
[snow-schema]: https://github.com/snowops-oss/snowopslabs/blob/43184a899d1eac50788fae5429cd8d110b6d5a58/docs/reference/scenario-schema.md#testing-a-check-script
[snow-runtime]: https://github.com/snowops-oss/snowopslabs/blob/43184a899d1eac50788fae5429cd8d110b6d5a58/runtimes/README.md
[snow-checks]: https://github.com/snowops-oss/snowopslabs/blob/43184a899d1eac50788fae5429cd8d110b6d5a58/src/pkg/checks/checks.go
[snow-license]: https://github.com/snowops-oss/snowopslabs/blob/43184a899d1eac50788fae5429cd8d110b6d5a58/LICENSE
[snow-notice]: https://github.com/snowops-oss/snowopslabs/blob/43184a899d1eac50788fae5429cd8d110b6d5a58/NOTICE
[snow-wsl]: https://github.com/snowops-oss/snowopslabs/blob/43184a899d1eac50788fae5429cd8d110b6d5a58/docs/getting-started/wsl.md
[edu-readme]: https://github.com/educates/educates-training-platform/blob/3106dc0dad0724a46d63383a64edee145dabb9c6/README.md
[edu-architecture]: https://educates.dev/about-educates
[edu-local]: https://educates.dev/features/local-authoring
[edu-downloads]: https://educates.dev/downloads
[edu-up]: https://github.com/educates/educates-training-platform/blob/3106dc0dad0724a46d63383a64edee145dabb9c6/client-programs/pkg/cmd/docker_workshop_deploy_cmd.go
[edu-down]: https://github.com/educates/educates-training-platform/blob/3106dc0dad0724a46d63383a64edee145dabb9c6/client-programs/pkg/cmd/docker_workshop_delete_cmd.go
[edu-example]: https://github.com/educates/educates-training-platform/tree/3106dc0dad0724a46d63383a64edee145dabb9c6/workshop-samples/lab-examiner-actions
[edu-license]: https://github.com/educates/educates-training-platform/blob/3106dc0dad0724a46d63383a64edee145dabb9c6/LICENSE
[edu-notice]: https://github.com/educates/educates-training-platform/blob/3106dc0dad0724a46d63383a64edee145dabb9c6/NOTICE
[edu-examiner]: https://github.com/educates/educates-training-platform/blob/3106dc0dad0724a46d63383a64edee145dabb9c6/workshop-images/base-environment/opt/gateway/src/backend/modules/examiner.ts
[edu-session]: https://github.com/educates/educates-training-platform/blob/3106dc0dad0724a46d63383a64edee145dabb9c6/session-manager/handlers/workshopsession.py
[sad-readme]: https://github.com/SadServers/sadservers/blob/9c22e678d05e2a9b7e0b3a32c24cac3efaa11dac/README.md
[sad-license]: https://github.com/SadServers/sadservers/blob/9c22e678d05e2a9b7e0b3a32c24cac3efaa11dac/README.md#code-license
[sad-scenarios]: https://github.com/SadServers/sadservers/blob/9c22e678d05e2a9b7e0b3a32c24cac3efaa11dac/scenarios/README.md
[sad-saint]: https://github.com/SadServers/sadservers/blob/9c22e678d05e2a9b7e0b3a32c24cac3efaa11dac/scenarios/saintjohn/README.md
[sad-saint-tree]: https://github.com/SadServers/sadservers/tree/9c22e678d05e2a9b7e0b3a32c24cac3efaa11dac/scenarios/saintjohn
[sad-cli]: https://docs.sadservers.com/docs/cli-tui/
[sad-faq]: https://sadservers.com/faq
[sad-terms]: https://docs.sadservers.com/docs/tc/#4-intellectual-property-rights
[killer-creators]: https://killercoda.com/creators
[killer-verify]: https://github.com/killercoda/scenario-examples/tree/e036f95d61194765d239a0732bfdba318fdaf181/verification
[killer-setup]: https://github.com/killercoda/scenario-examples/tree/e036f95d61194765d239a0732bfdba318fdaf181/foreground-background-scripts
[killer-tree]: https://github.com/killercoda/scenario-examples/tree/e036f95d61194765d239a0732bfdba318fdaf181
[ix-about]: https://labs.iximiuz.com/about
[ix-building]: https://labs.iximiuz.com/docs/custom-playgrounds/building-blocks
[ix-sample]: https://github.com/iximiuz/labs/blob/917521d6d15bfe084819b7e55d22cd776a6d855d/content-samples/sample-challenge/index.md
[ix-cli]: https://github.com/iximiuz/labctl/blob/19f758665e067ecef99e03eb37fcb26eb9abf87c/README.md
[ix-cli-license]: https://github.com/iximiuz/labctl/blob/19f758665e067ecef99e03eb37fcb26eb9abf87c/LICENSE
[ix-playgrounds-license]: https://github.com/iximiuz/labs/blob/917521d6d15bfe084819b7e55d22cd776a6d855d/playgrounds/LICENSE
[ix-terms]: https://labs.iximiuz.com/terms-and-conditions
[labtainers-readme]: https://github.com/mfthomps/Labtainers/blob/4ce624bec2cc297748d81a177037a4d307ee20f7/README.md
[labtainers-license]: https://github.com/mfthomps/Labtainers/blob/4ce624bec2cc297748d81a177037a4d307ee20f7/docs/license.md
[labtainers-designer]: https://github.com/mfthomps/Labtainers/blob/4ce624bec2cc297748d81a177037a4d307ee20f7/docs/labdesigner/labdesigner.pdf
[labtainers-checkwork]: https://github.com/mfthomps/Labtainers/blob/4ce624bec2cc297748d81a177037a4d307ee20f7/scripts/labtainer-student/bin/checkwork
[labtainers-example]: https://github.com/mfthomps/Labtainers/tree/4ce624bec2cc297748d81a177037a4d307ee20f7/labs/network-basics
[labtainers-headless]: https://github.com/mfthomps/Labtainers/blob/4ce624bec2cc297748d81a177037a4d307ee20f7/headless-lite/README.md
[instruqt-product]: https://instruqt.com/
[instruqt-cloud]: https://docs.instruqt.com/sandboxes/cloud-accounts
[instruqt-terraform]: https://docs.instruqt.com/sandboxes/manage/custom-resources
[instruqt-lifecycle]: https://docs.instruqt.com/sandboxes/lifecycle-scripts/scripting-overview
[instruqt-commands]: https://docs.instruqt.com/reference/cli/commands#instruqt-track-test
[instruqt-cli]: https://github.com/instruqt/cli/tree/de07844c911a3694b8d2d5477e8465614d250e3d
[instruqt-license]: https://github.com/instruqt/track-rsync-intro/blob/7288b15726b1514e777ebcd3626f0f9b7671dccd/LICENSE
[instruqt-terms]: https://instruqt.com/terms-of-service
[dev-readme]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/README.md
[dev-author]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/docs/authoring-labs.md
[dev-decisions]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/docs/decisions.md
[dev-selftest]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/app/server/selftest.js
[dev-checker]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/app/server/checker.js
[dev-license]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/LICENSE
[dev-check-lib]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/labs/_lib/labcheck.py
[dev-compose]: https://github.com/brixdorf/devops-labs/blob/488ea3428cf89e58c2bc5a03503f460e70ec05a2/compose.yaml
