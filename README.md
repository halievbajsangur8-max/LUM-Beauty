# LUMÉ Beauty 0.2.0 · iPhone, iOS 17+

Исходники для **первой комплексной проверки в Codemagic**. Компиляция iOS и работа на устройстве ещё не подтверждены. В репозитории нет готового IPA.

## Запуск с Windows

1. Распакуйте LumeBeauty-GitHub.zip. Загрузите содержимое в пустой приватный репозиторий GitHub. В корне ветки main рядом должны находиться codemagic.yaml, project.yml, ci и LumeBeauty. Можно использовать GitHub Desktop или команды из [BUILD.md](BUILD.md).
2. В Codemagic добавьте этот репозиторий как iOS App и выберите конфигурацию из codemagic.yaml. Запустите **ios-test** для main. Ключи Apple не требуются. Он собирает Release без подписи для устройства, затем запускает тесты Debug на симуляторе.
3. Для установки на iPhone настройте Apple Developer и выполните **ios-testflight**. Для получения подписанного архива без загрузки есть **ios-release**. Ни один workflow не отправляет приложение на App Review.

## Что попробовать

Откройте портрет, измените свет, примените один из первых восьми бесплатных фильтров, сравните с оригиналом и сохраните копию. Снова откройте проект и отмените последнюю правку. Затем откройте короткое видео со звуком и проверьте обрезку и экспорт в 720p. Для камеры нужен iPhone. Для проверки Premium на TestFlight нужны подписки в App Store Connect. Цены подставляет StoreKit.

[Состояние и ограничения](DEVELOPMENT_STATUS.md) · [Чек-лист проверки](docs/QA.md) · [Алгоритмы](docs/ALGORITHMS.md) · [Публикация](docs/PUBLISHING.md) · [Правовые проекты](docs/LEGAL.md) · [Материалы магазина](docs/STORE.md) · [Лицензии](docs/LICENSES.md)

## Структура

- project.yml генерирует общую схему LumeBeauty, приложение и тестовые цели через XcodeGen. Редактируйте спецификацию. Сгенерированный проект в Git не входит.
- LumeBeauty/Core содержит локальный Swift Package LumeCore с настройками, пресетами, историей и декодированием превью.
- App, DesignSystem, Models и Features содержат интерфейс SwiftUI и модели состояния. В Services находятся обработка, хранение, камера, экспорт и StoreKit 2.
- Localization содержит String Catalog и InfoPlist.xcstrings на шести языках. Config/LumeBeauty.storekit используется только для Run в Debug.
- ci содержит автоматизацию macOS и переносимые проверки. При установленном Python и PyYAML на Windows можно отдельно запустить `py ci/check.py` и `py ci/test_ci.py`.
