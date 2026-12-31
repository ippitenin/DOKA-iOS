<p align="center">
  <img src="media/doka-icon.png" alt="DOKA" width="150">
</p>

<h1 align="center">DOKA для iPhone</h1>

<p align="center">
  <b>Голосовая диктовка, которая работает на самом телефоне и пишет в любое приложение.</b><br>
  Говорите по-русски, по-английски или по-украински и получайте текст со знаками препинания. Сеть и аккаунт не нужны.
</p>

<p align="center">
  <a href="README.md">English</a> · <b>Русский</b>
</p>

<p align="center">
  <a href="https://github.com/ippitenin/DOKA-iOS/actions/workflows/build.yml"><img alt="Сборка" src="https://github.com/ippitenin/DOKA-iOS/actions/workflows/build.yml/badge.svg"></a>
  <img alt="iOS 26+" src="https://img.shields.io/badge/iOS-26%2B-1f2328?logo=apple">
  <img alt="Swift, SwiftUI" src="https://img.shields.io/badge/Swift-SwiftUI-f05138?logo=swift&logoColor=white">
  <a href="LICENSE"><img alt="Лицензия GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-blue"></a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/hero-ru-dark.webp">
  <img src="media/hero-ru-light.webp" alt="DOKA на трёх экранах: главная, запись голоса с живой волной и клавиатура DOKA в «Напоминаниях»">
</picture>

DOKA записывает голос, распознаёт его на iPhone и отдаёт текст. Клавиатура DOKA делает то же самое в «Заметках»,
мессенджерах, почте и других приложениях. Версия для Mac лежит в
[DOKA-macOS](https://github.com/ippitenin/DOKA-macOS).

> Готовой сборки для скачивания пока нет. DOKA для iPhone ставится из исходников, об этом раздел
> [«Сборка из исходников»](#сборка-из-исходников).

## Как диктовать

<table>
  <tr>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/keyboard-ru-dark.webp">
        <img src="media/keyboard-ru-light.webp" alt="Диктовка с клавиатуры DOKA в «Напоминаниях»: нажатие, волна голоса, готовый текст у курсора" width="260">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/action-ru-dark.webp">
        <img src="media/action-ru-light.webp" alt="Запись по кнопке действия: обычная клавиатура в «Напоминаниях», на Dynamic Island идёт время" width="260">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/dictation-ru-dark.webp">
        <img src="media/dictation-ru-light.webp" alt="Запись голоса в самом приложении DOKA" width="260">
      </picture>
    </td>
  </tr>
  <tr>
    <td valign="top"><b>С клавиатуры DOKA</b><br>Нажмите «Диктовать», скажите фразу и нажмите галочку. Текст встанет у курсора в любом приложении.</td>
    <td valign="top"><b>Кнопкой действия</b><br>Зажмите кнопку сбоку, скажите фразу и зажмите ещё раз. Клавиатура может быть любой, текст вставится, когда вы коснётесь глобуса.</td>
    <td valign="top"><b>В приложении</b><br>Нажмите большую кнопку на главной и говорите. Готовый текст сразу окажется в буфере обмена.</td>
  </tr>
</table>

Ту же команду «Диктовать» запускают Пункт управления, экран блокировки и Siri.

## Dynamic Island

Запись видно, даже когда DOKA свёрнута. С острова можно начать диктовку, закончить её или отменить, а готовый текст
появляется на нём же.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/island-ru-dark.webp">
  <img src="media/island-ru-light.webp" alt="Dynamic Island свёрнутый и раскрытый: DOKA дежурит, идёт запись, текст скопирован">
</picture>

## Экраны

<table>
  <tr>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/history-ru-dark.webp">
        <img src="media/history-ru-light.webp" alt="История диктовок по дням" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/files-ru-dark.webp">
        <img src="media/files-ru-light.webp" alt="Раздел «Файлы» с библиотекой расшифровок" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/transcript-ru-dark.webp">
        <img src="media/transcript-ru-light.webp" alt="Расшифровка разговора со спикерами и плеером" width="240">
      </picture>
    </td>
  </tr>
  <tr>
    <td valign="top"><b>История</b><br>Последние 200 диктовок с поиском, выгрузкой и плеером.</td>
    <td valign="top"><b>Файлы</b><br>Аудио и видео расшифровываются прямо на iPhone, без сети.</td>
    <td valign="top"><b>Расшифровка</b><br>Тайм-коды, плеер и выгрузка в TXT, SRT и VTT. Спикеров различает облачная Nexara.</td>
  </tr>
  <tr>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/dictionary-ru-dark.webp">
        <img src="media/dictionary-ru-light.webp" alt="Словарь замен" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/dashboard-ru-dark.webp">
        <img src="media/dashboard-ru-light.webp" alt="Дашборд со скоростью речи и графиком" width="240">
      </picture>
    </td>
    <td width="33%" align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="media/settings-ru-dark.webp">
        <img src="media/settings-ru-light.webp" alt="Настройки DOKA" width="240">
      </picture>
    </td>
  </tr>
  <tr>
    <td valign="top"><b>Словарь</b><br>Свои замены и 352 готовых названия. «В телеграме» превращается в «в Telegram».</td>
    <td valign="top"><b>Дашборд</b><br>Сколько надиктовано, с какой скоростью и насколько голос быстрее печати.</td>
    <td valign="top"><b>Настройки</b><br>Движок, язык речи, клавиатура, звуки и хранение записей.</td>
  </tr>
</table>

## Возможности

- **Распознавание без сети.** Модель [tinyasr](https://github.com/dkaraush/tinyasr) лежит внутри приложения и
  занимает около 45 МБ. Она работает сразу после установки, в авиарежиме тоже.
- **Смешанная речь.** Английские слова внутри русской фразы обычно остаются латиницей:
  «Мне нравится эта идея, let's do it tomorrow».
- **Статистика.** Число слов, скорость речи и сравнение с печатью, которое считает встроенный тест.
- **Два языка интерфейса**, русский и английский, светлая и тёмная тема.

### Насколько хорошо распознаёт

Замер 29 декабря 2026 года на iPhone 15 Pro с iOS 27.2.1. Один диктор, короткие бытовые фразы на русском.

| Что измеряли | Результат |
|---|---|
| 80 фраз вслух, 478 слов | без ошибок |
| 20 из этих фраз шёпотом | 24 ошибки на 120 слов |
| Распознавание фразы на 4–8 с | 0,06 с, медиана |
| Распознавание 40–60 с речи | 1,3 с, медиана |
| Память приложения с моделью | около 90 МБ, на длинных записях до 204 МБ |

На других голосах, с акцентом и в шуме цифры могут отличаться.

## Как настроить

Подробная справка с рисунками лежит в самом приложении: «Настройки» → «Как пользоваться».

<details>
<summary><b>Клавиатура DOKA, 3 шага</b></summary>

iOS не даёт клавиатурам микрофон. Записывает приложение, а клавиатура его об этом просит.

1. В приложении откройте **«Первые шаги»** и нажмите **«Открыть Настройки»**.
2. Нажмите **«Клавиатуры»**, включите DOKA и **«Разрешить полный доступ»**. Без него клавиатура не получит текст от приложения.
3. Вернитесь в DOKA и включите переключатель **«Клавиатура DOKA»** на главной.

Пока дежурство включено, микрофон активен и iOS показывает оранжевую точку. Звук между диктовками сразу
отбрасывается и нигде не сохраняется. Через час без диктовок дежурство выключается само и возвращается,
когда вы открываете DOKA. Включить его можно и с самой клавиатуры.

</details>

<details>
<summary><b>Кнопка действия, iPhone 15 Pro и новее</b></summary>

Есть на iPhone 15 Pro и новее. Настраивается один раз:

1. В настройках DOKA откройте **«Кнопка действия»** → **«Настроить кнопку»** и нажмите **«Добавить команду»**.
2. В Настройках iPhone откройте **«Кнопка действия»** → **«Быстрая команда»** и выберите **«Диктовка DOKA»**.
3. Зажмите кнопку, скажите фразу и зажмите ещё раз. На вопросы iPhone ответьте **«Разрешить»** и **«Разрешать всегда»**.

Дошла ли команда до DOKA, видно на той же странице «Настроить кнопку». Кнопка вибрирует и без разрешений.

Первое нажатие начинает запись, второе заканчивает. Отпускание кнопки iOS приложениям не сообщает. Если открыта
клавиатура DOKA, текст встанет у курсора сам, если другая, вставится по глобусу. Одну минуту он ждёт клавиатуру, а
в буфер обмена попадает сразу. Запись может заканчиваться и сама, после трёх секунд тишины.

</details>

## Движки распознавания

| Движок | Где работает | Языки | Особенности |
|---|---|---|---|
| tinyasr, по умолчанию | на iPhone | русский, английский, украинский | внутри приложения, качать нечего |
| Apple SpeechTranscriber | на iPhone | русского нет | язык загружает система |
| Whisper (WhisperKit) | на iPhone | много | загрузка 0,5–1,6 ГБ |
| Nexara | в облаке | много | нужен ключ API |

## Приватность

| Движок | Что уходит с iPhone |
|---|---|
| tinyasr, Apple, Whisper | ничего, распознавание идёт на устройстве |
| Nexara | запись отправляется на `api.nexara.ru` |

История, статистика и словарь хранятся на iPhone. Звук диктовки удаляется сразу после распознавания, если не
включить его хранение в настройках. Ключ Nexara лежит в Связке ключей. Клавиатура не читает буфер обмена, и кода для работы с сетью в ней нет. Файлы
расшифровываются на iPhone и уходят в Nexara, только если выбрать её самому.

## Сборка из исходников

Нужны Mac с Xcode 26 или новее, [XcodeGen](https://github.com/yonaskolb/XcodeGen) и Rust, которым собирается библиотека tinyasr.

```bash
brew install xcodegen rustup
export PATH="/opt/homebrew/opt/rustup/bin:$PATH"
rustup toolchain install stable --profile minimal \
  --target aarch64-apple-ios,aarch64-apple-ios-sim,aarch64-apple-darwin

git clone https://github.com/ippitenin/DOKA-iOS.git
cd DOKA-iOS
./scripts/dev.sh             # собрать и запустить в симуляторе
```

Первая сборка скачивает tinyasr с моделями, около 40 МБ, и сверяет их хэши.

Чтобы поставить DOKA на свой iPhone, хватит бесплатного Apple ID:

```bash
cp Signing.local.example Signing.local   # впишите свою команду и идентификатор
./scripts/device.sh trial
```

С бесплатным аккаунтом приложение работает 7 дней, потом команду нужно повторить. Подробнее
в [CONTRIBUTING.ru.md](CONTRIBUTING.ru.md).

## Благодарности

Версии и уведомления собраны в [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

- [tinyasr](https://github.com/dkaraush/tinyasr), GPL-3.0 с дополнительным разрешением для магазинов приложений
- [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift), MIT
- [Silero VAD](https://github.com/snakers4/silero-vad), MIT

## Лицензия

[GPL-3.0](LICENSE) © Илья Питенин

DOKA можно использовать, изучать, менять и распространять. Копии и производные работы остаются под GPL-3.0,
с полным исходным кодом и указанием автора.
