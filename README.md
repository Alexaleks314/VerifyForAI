# VerifyForAI

## Русский

VerifyForAI — локальное веб-приложение, которое проверяет изображения на признаки генерации или редактирования с помощью ИИ. Веб-интерфейс на Flutter отправляет изображение в API на FastAPI. Сначала анализируются метаданные; при выборе уровня 2 визуальный классификатор запускается, только если проверка метаданных не обнаружила сигнал ИИ.

Результат — оценка, а не доказательство происхождения изображения. Метаданные могут отсутствовать, изменяться или удаляться при обработке изображения. Визуальная классификация также может ошибаться.

### Возможности

- Проверка метаданных EXIF, XMP, строк файла и данных C2PA.
- Визуальная оценка с помощью Smaug-AI-Image-Detector.
- Два уровня: проверка метаданных и расширенная проверка с визуальным классификатором.
- Веб-интерфейс на английском и русском языках.

### Структура проекта

- `server.py` — API для загрузки и анализа изображений (`POST /analyze`).
- `main.py` — последовательность проверок и выбор уровня анализа.
- `metadata_analyzer/` — извлечение и анализ метаданных, включая `c2patool.exe`.
- `embedding_analyzer/` — обёртка и файлы модели Smaug-AI-Image-Detector.
- `verify_for_ai_flutter/` — клиентское веб-приложение Flutter.
- `uploaded_images/` — каталог временных загруженных файлов.

### Запуск из исходного кода

Необходимы Python, Flutter с поддержкой веб-приложений и зависимости из `requirements.txt`. Если файлы модели не включены или ещё не загружены, для их получения при первом запуске нужен интернет. Анализ может выполняться на CPU; совместимый PyTorch для GPU может потребовать отдельной установки.

В корне проекта создайте виртуальное окружение и установите зависимости Python:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

В одном терминале запустите API:

```powershell
.\run_server.bat
```

В другом терминале запустите веб-клиент:

```powershell
.\run_web.bat
```

В режиме разработки клиент доступен по адресу `http://localhost:8000`, API — `http://localhost:8001`. Оба процесса должны быть запущены одновременно. Скрипты запуска используют расположение проекта, а не фиксированный путь на компьютере.

### Хранение изображений

API временно сохраняет изображение в `uploaded_images/` на время проверки и удаляет его после завершения анализа — как при успехе, так и при ошибке. Если процесс API будет принудительно завершён до очистки, файл может остаться в каталоге; такие остаточные файлы можно удалить вручную. Каталог исключён из Git.

### Лицензии и атрибуция

- **Smaug-AI-Image-Detector — Apache License 2.0.** В репозитории имеется файл `embedding_analyzer/LICENSE`; модельная карточка также указывает Apache-2.0 для базовой модели **EmbeddingGemma-2**.
- **Код VerifyForAI:** в корне репозитория нет файла лицензии проекта, поэтому условия повторного использования самого приложения здесь не определены.
- **`metadata_analyzer/c2patool.exe`:** отдельный файл лицензии или сведения о лицензии этой сборки в репозитории не обнаружены. Условия распространения бинарного файла требуют проверки.
- **Зависимости Flutter, Python и шрифты Ubuntu:** это сторонние компоненты со своими лицензиями. Для распространения приложения следует сверяться с лицензиями конкретных используемых версий и сохранять необходимые уведомления.

Этот перечень отражает сведения, найденные в репозитории, и не заменяет проверку лицензий всех зависимостей и компонентов.

---

## English

VerifyForAI is a local web application that checks images for signs of AI generation or editing. Its Flutter web client sends images to a FastAPI service. The service analyzes metadata first; at level 2, it runs the visual classifier only if the metadata check has not already found an AI signal.

Results are estimates, not proof of an image's origin. Metadata may be absent, changed, or removed during editing. Visual classification can also be incorrect.

### Features

- Checks EXIF, XMP, embedded file strings, and C2PA data.
- Provides a visual estimate using Smaug-AI-Image-Detector.
- Offers two levels: metadata analysis and an extended check with the visual classifier.
- Flutter web interface in English and Russian.

### Project structure

- `server.py` — image upload and analysis API (`POST /analyze`).
- `main.py` — analysis flow and level selection.
- `metadata_analyzer/` — metadata extraction and analysis, including `c2patool.exe`.
- `embedding_analyzer/` — wrapper and files for Smaug-AI-Image-Detector.
- `verify_for_ai_flutter/` — Flutter web client.
- `uploaded_images/` — temporary upload directory.

### Running from source

Python, Flutter with web support, and the dependencies in `requirements.txt` are required. If model files are not included or already downloaded, internet access is needed to obtain them on first use. Inference can run on a CPU; a compatible PyTorch GPU build may require separate installation.

Create a virtual environment and install the Python dependencies from the project root:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

Start the API in one terminal:

```powershell
.\run_server.bat
```

Start the web client in a second terminal:

```powershell
.\run_web.bat
```

In development, the client is available at `http://localhost:8000` and the API at `http://localhost:8001`. Both processes must be running. The startup scripts resolve paths relative to the project folder rather than a computer-specific location.

### Image storage

The API temporarily stores an image in `uploaded_images/` while analyzing it, then deletes it when analysis completes, whether it succeeds or fails. If the API process is forcibly terminated before cleanup, a file may remain in the directory and can be removed manually. Git ignores this directory.

### Licenses and attribution

- **Smaug-AI-Image-Detector — Apache License 2.0.** Its license is included at `embedding_analyzer/LICENSE`; the model card also states Apache-2.0 for its base model, **EmbeddingGemma-2**.
- **VerifyForAI application code:** there is no project-level license file in the repository, so reuse terms for the application itself are not specified here.
- **`metadata_analyzer/c2patool.exe`:** no separate license file or license details for this binary were found in the repository. Its redistribution terms need verification.
- **Flutter and Python dependencies, and Ubuntu fonts:** these are third-party components with their own licenses. Distribution should follow the licenses for the specific versions used and retain required notices.

This list reflects information found in the repository and is not a complete license review of every dependency and component.

