# Первая сборка с Windows

## 1. Передать исходники на GitHub

Установите Git for Windows. Создайте на GitHub пустой приватный репозиторий LumeBeauty без README, лицензии и .gitignore. В PowerShell из папки со скачанным файлом выполните один из двух вариантов. В адресе замените YOUR_ACCOUNT на имя владельца. Используйте обычный вход Git Credential Manager, не вставляйте токен в URL.

**Вариант с историей**, если скачан LumeBeauty-0.2.bundle

```powershell
git clone -b main .\LumeBeauty-0.2.bundle LumeBeauty
cd LumeBeauty
git remote set-url origin https://github.com/YOUR_ACCOUNT/LumeBeauty.git
git push -u origin main
```

**Вариант с ZIP**, если нужен только снимок исходников

```powershell
Expand-Archive .\LumeBeauty-GitHub.zip -DestinationPath .\Studio
cd .\Studio
git init -b main
git add .
git commit -m "Import LumeBeauty baseline"
git remote add origin https://github.com/YOUR_ACCOUNT/LumeBeauty.git
git push -u origin main
```

Для второго варианта Git должен знать ваше имя и email. На GitHub в корне ветки main должны сразу отображаться codemagic.yaml, project.yml, ci и LumeBeauty. Не загружайте сам архив в репозиторий.

## 2. Первый запуск без Apple Developer

1. В [Codemagic](https://codemagic.io/apps) подключите GitHub в настройках команды. Дайте приложению Codemagic доступ к выбранному репозиторию.
2. Нажмите Add application, выберите GitHub, репозиторий и тип iOS App. Выберите конфигурацию codemagic.yaml и ветку main. Если появится Check for configuration file, нажмите её.
3. Start new build → main → **ios-test** → Start new build. Подпись App Store, ключи Apple, интеграция LumeBeauty-ASC и группа переменных для этого workflow не используются. Машина mac_mini_m2 должна быть доступна на тарифе.
4. В логе проверьте версию Xcode, SDK, генерацию схемы, разрешение SwiftPM и результаты PreviewTests, RecipeTests, RenderTests и LaunchTests. В Artifacts скачайте Tests.xcresult.zip, unsigned-release.log, test.log, pipeline.log и version.txt. Набор артефактов зависит от достигнутой стадии. Текстовые логи читаются на Windows. В xcresult хранятся подробные результаты Apple.
5. Если сборка упала, передайте первый блок с error: и контекстом, название шага и version.txt. Удалите приватные данные. Если ошибка произошла до появления артефактов, скопируйте лог шага из интерфейса. После исправления перезапустите ios-test на новом коммите.

Сначала собирается вся цель приложения для generic/platform=iOS в Release с отключённой подписью. Этот результат нельзя установить на iPhone. Затем выполняется Debug test на симуляторе. Сценарий использует стабильную ветку Xcode latest, проверяет iOS SDK ≥ 26 и скачивает XcodeGen 2.49.1 с проверкой SHA-256. Схема создаётся заново для каждого запуска. Симулятор выбирается из доступных iPhone с iOS ≥ 17 по старшей установленной версии. Локальная подпись симулятора ad hoc не требует сертификата Apple Distribution.

## 3. Подготовить подпись после зелёной сборки

1. В [Apple Developer](https://developer.apple.com/account/) с действующим членством откройте Certificates, Identifiers & Profiles → Identifiers → плюс → App IDs → App. Зарегистрируйте явный Bundle ID. Значение com.lumebeauty.app предложено для старта, его доступность не проверялась. Если занято, измените строку с якорем &bundle в codemagic.yaml. Скрипт перенесёт её в генерируемую спецификацию для всех трёх targets. Не меняйте шаблон com.lumebeauty.app в project.yml отдельно.
2. В [App Store Connect](https://appstoreconnect.apple.com/) → Apps → плюс → New App выберите iOS, язык, доступное название, тот же Bundle ID и собственный SKU. В App Information скопируйте числовой Apple ID приложения. Это не Team ID.
3. В Users and Access → Integrations → App Store Connect API создайте Team Key с правами App Manager для загрузки сборок. При необходимости Account Holder сначала запрашивает доступ к API. Скачайте .p8 один раз и сохраните в защищённом хранилище. Скопируйте Key ID и Issuer ID.
4. В Codemagic → Team settings → Integrations → Developer Portal / App Store Connect настройте соединение **LumeBeauty-ASC** с тем же регистром, загрузите .p8, укажите Key ID и Issuer ID. Для управления сертификатами через API требуются подходящие права команды. При их отсутствии используйте существующую пару сертификата и профиля от администратора.
5. В Team settings → Code signing identities → iOS certificates создайте Apple Distribution через интеграцию либо импортируйте .p12 с закрытым ключом и паролем в защищённую форму. В iOS provisioning profiles получите или загрузите профиль App Store Connect для явного Bundle ID и этого сертификата. Если его нет, создайте его в Apple Developer → Profiles → плюс → Distribution → App Store Connect, выберите App ID и сертификат. Проверьте срок действия и команду. Team ID берётся из профиля. При нескольких командах выберите совпадающие идентификаторы. ios_signing выбирает сохранённую пару при сборке, xcode-project use-profiles применяет профиль.
6. В Environment variables создайте группу **lume_app_store** с переменной **APP_STORE_APPLE_ID** для числового Apple ID, разрешите группе доступ к приложению. Ключи и пароли не должны попадать в Git, YAML, сообщения или логи.

## 4. Подписанные сборки

- **ios-release** запускается вручную через Start new build. Номер берётся из BUILD_NUMBER Codemagic. Заберите IPA из build/ios/ipa, LumeBeauty.dSYM.zip, version.txt и логи в Artifacts. Сборка не выгружается. IPA для App Store нельзя установить напрямую как Ad Hoc.
- **ios-testflight** запускайте вручную после проверки продукта и подписания. Интеграция запрашивает максимальный номер в App Store Connect и TestFlight по версиям iOS. Пустой успешный ответ даёт 1, целое число увеличивается на 1. Ошибка API или неподдерживаемый формат прерывает запуск. Не запускайте две загрузки параллельно, дождитесь обработки предыдущей. Версия 0.2.0 меняется через MARKETING_VERSION в project.yml.
- После загрузки через auth: integration дождитесь обработки в App Store Connect → TestFlight. При необходимости заполните сведения об экспортном контроле. Создайте внутреннюю группу, добавьте пользователей App Store Connect, назначьте обработанную сборку. На iPhone установите TestFlight и примите приглашение. Флаги submit_to_testflight и submit_to_app_store выключены. Первый отвечает за внешнее бета-ревью, загрузка в App Store Connect выполняется отдельно. Отправка на публичную модерацию требует отдельного решения владельца.

В YAML нет автоматических триггеров. Не добавляйте вебхуки с автозапуском подписанных workflow и не запускайте их для недоверенных веток.

## Сверка конфигурации

[Codemagic для native iOS](https://docs.codemagic.io/yaml-quick-start/building-a-native-ios-app/) · [Подписание](https://docs.codemagic.io/yaml-code-signing/signing-ios/) · [Публикация](https://docs.codemagic.io/yaml-publishing/app-store-connect/) · [Схема YAML](https://codemagic.io/codemagic-schema.json) · [Требования Apple](https://developer.apple.com/news/upcoming-requirements/)

Проверка схемы не подтверждает доступ к машине, права команды, совместимость выбранного образа и фактическую подпись. Перед релизом сверьте version.txt с требованиями Apple на дату загрузки.
