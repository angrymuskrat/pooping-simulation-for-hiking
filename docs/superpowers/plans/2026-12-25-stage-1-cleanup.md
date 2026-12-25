# План: этап 1, эталон и удаление лишнего (Т01–Т03)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** убрать бумагу, видимость с тропы и панораму, не изменив расчёт равновесия, и получить общий запуск тестов, который это докажет.

**Architecture:** сначала фиксируем ответы решателя и рейтинга в `golden/`, затем удаляем функции по одной и сверяемся с эталоном. Номера сцен показа заменяем именованными константами, чтобы удаление сцен не ломало логику. До Т12 второго балла нет: при равных успехах место делится.

**Tech Stack:** Godot 4.5.1, GDScript, Python 3 (стандартная библиотека; SciPy только в `test_reference.py`).

**Spec:** [docs/backlog.md](../../backlog.md), задачи Т01–Т03.

## Global Constraints

- Решатель `sim/balance.gd` и геометрию `sim/pose.gd` на этом этапе не менять.
- Быстрый набор тестов: не дольше 1 минуты.
- В `sim/`, тестах и README не остаётся упоминаний бумаги; в `sim/` не остаётся `privacy`, `panorama`, `sight`.
- `presentation/` (речь, PowerPoint), `PLAN.md` и `TECH.md` не трогать: это Т21 и история проекта.
- Тексты интерфейса на русском, отступы в GDScript табами.
- Сообщения коммитов заканчиваются строкой `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`.

## Review Focus

1. **Ошибка в скрипте теста.** Godot после упавшего `assert` не завершается, а висит. Запуск должен остановить тест по тайм-ауту и засчитать отказ. → Задача 1, шаг 1.
2. **Godot не найден.** `.tools/` не попадает в Git, поэтому в worktree движка нет. Нужны поиск в основной копии и понятная ошибка. → Задача 1, шаг 1.
3. **Нажатие удалённых клавиш B и V.** Ничего не происходит, поза и камера не меняются. → Задачи 2 и 3, шаг 1.
4. **Клавиша End и перемотка за конец показа.** End открывает награждение, а не пустую сцену. → Задача 2, шаг 1.
5. **Ничьи в награждении.** Три техники делят второе место; все три должны появиться на экране. → Задача 3, шаг 1.

## Файлы

| Файл | Что с ним |
|---|---|
| `run_tests.py`, `test_runner.py` | создать: общий запуск и его проверка |
| `test_golden.gd`, `golden/solver.jsonl`, `golden/rating.json` | создать: эталон |
| `sim/terrain.gd` | создать: высота рельефа, перенесённая из `sight.gd` |
| `sim/paper_lab.gd`, `sim/paper_model.gd`, `sim/bench.gd`, `sim/art/paper.gdshader`, `test_paper.gd`, `design/paper-lab-v1.png` | удалить вместе с `.uid` |
| `sim/sight.gd`, `sim/sight_panel.gd`, `test_sight.gd` | удалить вместе с `.uid` |
| `sim/main.gd`, `sim/presentation.gd`, `sim/series.gd`, `sim/ranking.gd`, `sim/mountains.gd` | правка |
| `test_presentation.gd`, `test_series.gd`, `test_profiles.gd`, `test_flight.gd`, `capture_talk.gd`, `strength_report.py`, `README.md` | правка |

---

### Task 0: Рабочая ветка

- [ ] **Step 1:** Код лежит в `codex/hiking-simulator`, а текущая ветка отстаёт от неё на один коммит. Подтянуть его:

Run: `git merge --ff-only codex/hiking-simulator`
Expected: `Fast-forward`; `git log -1 --format=%h` выводит `3fc720f`.

- [ ] **Step 2:** Закоммитить бэклог и план: `docs: add realism backlog and stage 1 plan`.

### Task 1: Эталон и общий запуск (Т01)

**Interfaces — Produces:**
- `python run_tests.py [--full] [--godot PATH] [имя ...]` → код 0, если всё прошло, иначе 1. Имя — часть после `test_`, например `flight`.
- В `run_tests.py`: `find_godot(explicit: str | None, root: Path) -> Path`; `run_one(cmd: list[str], timeout: float) -> tuple[bool, str]`.
- `golden/rating.json`: `{"0": [{"id": int, "v": [int, int, int, int], "counts": [сухо, мокро]}, ...]}`, 20 записей на тело.

- [ ] **Step 1: Написать `test_runner.py`** (`unittest`)

```python
def test_nonzero_exit_fails(self):
    self.assertFalse(run_one([sys.executable, "-c", "raise SystemExit(3)"], 10)[0])
def test_script_error_fails_even_with_exit_zero(self):
    self.assertFalse(run_one([sys.executable, "-c", "print('SCRIPT ERROR: x')"], 10)[0])
def test_hang_is_stopped(self):
    start = time.monotonic()
    ok, log = run_one([sys.executable, "-c", "import time; time.sleep(60)"], 1)
    self.assertFalse(ok); self.assertIn("timeout", log)
    self.assertLess(time.monotonic() - start, 10)
def test_missing_godot_explains(self):
    with self.assertRaisesRegex(SystemExit, "--godot"):
        find_godot("no/such/godot.exe", Path("."))
def test_success(self):
    self.assertTrue(run_one([sys.executable, "-c", "print('ok')"], 10)[0])
```

- [ ] **Step 2:** Run: `python -m unittest test_runner` → FAIL, нет модуля `run_tests`.

- [ ] **Step 3: Написать `run_tests.py`**
  - Поиск движка: `--godot`; переменная `GODOT`; `.tools/engine/*console.exe` в корне; то же в основной копии (родитель `git rev-parse --git-common-dir`). Явно указанный, но отсутствующий путь — сразу ошибка.
  - Если нет `sim/.godot`, один раз выполнить `--headless --path sim --import`.
  - Команда теста: `<godot> --headless --path sim --script ../test_<имя>.gd`.
  - Отказ: ненулевой код, тайм-аут или строка `SCRIPT ERROR`, `Parse Error`, `Assertion failed` в выводе. При тайм-ауте завершать всё дерево процессов (`taskkill /T /F /PID`), только своё.
  - Параллельно не больше `min(8, число ядер // 2)` процессов.
  - **Быстрый набор:** pose, golden, balance, optimizer, paper, pelvis, flight, sight, anthro, ui; тайм-аут 60 с. После balance — `test_reference.py` тем Python, в котором есть SciPy (`.venv` корня, затем основной копии); если SciPy нет, явно вывести «пропущен», не «прошёл».
  - **Полный набор:** быстрый, presentation, затем цепочкой profiles → series (оба пишут `build/men.csv`, вместе их запускать нельзя), и views без `--headless`; тайм-аут 900 с.
  - `test_strength.gd` не входит в наборы: это генератор данных, запускается по имени `strength`.
  - Итог: таблица «тест, результат, секунды»; для упавших — последние 20 строк вывода.

- [ ] **Step 4:** Run: `python -m unittest test_runner` → `OK`, 5 тестов.

- [ ] **Step 5: Написать `test_golden.gd`**
  - 1200 случаев из генератора с зерном 2512: по 300 на технику, уклон 0–30, разворот 0–359, высота 36–68, наклон −5…55, сдвиг −12…12, тело 0–2, μ 0,30 или 0,70, руки вкл/выкл.
  - Строка `golden/solver.jsonl`: входы, `state`, `effort`, `knees`, `hips`, `elbows`. Случай с `pose.issue` записывается как `invalid`.
  - С ключом `-- --update` перезаписывает файл. Без ключа сравнивает: `state` точно, числа с допуском 0,001. При расхождении печатает первые 5 и выходит с кодом 1. Отсутствие файла — тоже отказ.

- [ ] **Step 6:** Создать эталон с `--update`, затем Run: `python run_tests.py golden` → PASS.

- [ ] **Step 7: Эталон рейтинга.** Создать `golden/rating.json` для тела 0. Порядок `id`: техника × 5 + разворот / 45. Значения `v[1:]` и `counts`:

| Техника | 0° | 45° | 90° | 135° | 180° |
|---|---|---|---|---|---|
| Без опоры | 60,46,8 · 16/9 | то же | то же | то же | то же |
| Ствол | 40,46,−8 · 16/16 | 40,46,−8 · 16/12 | 40,46,−8 · 16/9 | 60,28,8 · 16/9 | 40,46,−8 · 16/9 |
| Упор спереди | 60,28,0 · 16/9 | 60,28,8 · 16/9 | 60,46,0 · 16/9 | 60,28,0 · 16/9 | 60,28,0 · 16/9 |
| Упор сзади | 40,10,8 · 16/9 | то же | то же | то же | то же |

  В `test_series.gd` добавить проверку: для каждого тела из файла строки `s.books[тело]` совпадают по `id`, `v` и `stages[2].counts`.

- [ ] **Step 8: Убедиться, что запуск ловит поломку.** Временно заменить в `balance.gd` `0.046*0.43` на `0.046*0.53`. Run: `python run_tests.py` → код 1, упал `golden`. Вернуть строку: `git diff --exit-code sim/balance.gd` без вывода.

- [ ] **Step 9:** Run: `python run_tests.py` → код 0, до 60 с. Run: `python run_tests.py --full` → код 0. Полный набор идёт около 8 минут, почти всё время занимает series.

- [ ] **Step 10:** В README заменить список отдельных тестовых команд на `python run_tests.py` и `python run_tests.py --full`. Коммит: `test: add golden data and one test command`.

### Task 2: Убрать бумагу (Т02)

**Interfaces — Produces** (`sim/presentation.gd`): константы `RULES=9, GRID=10, REVEAL=11, SILVER=12, WINNER=13, FINALE=14`, `BEAT=20.0`, `END=BEAT*CUES.size()` (300 с). Все сравнения `cue` с числами от 9 и выше переходят на эти константы.

- [ ] **Step 1: Изменить тесты**
  - `test_presentation.gd`: цикл на `int(p.END)` секунд, ожидание `p.cue==mini(p.FINALE,(second+1)/20)`; `check(p.CUES.size()==15 and p.END==300,"scenes")`; поза проверяется для `i<9 or i==p.FINALE`; удалить проверку `tear`; `seek(360)` → `seek(p.END+50)` с ожиданием `p.time==p.END`; `seek(216)` → `seek(116)`; снимки `--preview` для `[0,6,8,p.GRID,p.SILVER,p.WINNER,p.FINALE]`.
  - Там же: `key(p,KEY_END)` → `check(p.cue==p.REVEAL,"awards")`.
  - `test_ui.gd`: отправить `KEY_B` → `check(lab.parameters()==before and lab.ui.visible and lab.camera.current,"no paper")`.
  - `test_profiles.gd`: `seek(335)` → `seek(lab.show_mode.WINNER*20+15)`.

- [ ] **Step 2:** Run: `python run_tests.py ui presentation` → FAIL: `no paper`, `scenes`.

- [ ] **Step 3: Удалить файлы** из таблицы выше (строка про бумагу).

- [ ] **Step 4: `sim/main.gd`.** Убрать `paper_lab`, `switch_lab`, кнопку «Бумага B», обработку `KEY_B`, ключ `--paper-shots`, строку в `layout()`. Вкладки техник сдвинуть на место кнопки: `253+i*174`. `lab_layer` оставить, на нём живёт показ. `outdoor_lights` убрать, если не останется читателей.

- [ ] **Step 5: `sim/presentation.gd`.** Убрать `Paper`, `paper`, `bench`, `outdoors()`, строки `CUES` 9–11, ветки `cue in [9,10,11]`. `KEY_END` ведёт на `REVEAL*BEAT`. Общее время в шапке считать из `END`. Массив `[4,2,1][cue-14]` индексировать как `cue-REVEAL`.

- [ ] **Step 6: `capture_talk.gd`.** Удалить дорожки `tear` и `strong`.

- [ ] **Step 7: README.** Удалить раздел «Лаборатория бумаги», строку клавиши B, упоминания в первом абзаце, показе и методике, команды про бумагу. В шпаргалке убрать строки 3:00, 3:20, 3:40 и пересчитать время после них. Длительность показа — 5 минут.

- [ ] **Step 8:** Run: `git grep -niE "paper|бумаг|bench" -- sim "test_*.gd" "capture_*.gd" README.md` → пусто. Убрать `paper` из `run_tests.py`.

- [ ] **Step 9:** Run: `python run_tests.py` и `python run_tests.py presentation profiles` → код 0. `golden` прошёл без `--update`.

- [ ] **Step 10:** Коммит: `feat!: remove paper experiment`.

### Task 3: Убрать видимость и панораму (Т03)

**Interfaces — Produces:**
- `sim/terrain.gd`: `func ground(x: float, z: float) -> float` (шум с зерном 106 и частотой 1,48, формула из `sight.gd` без изменений). `height()` не переносить: после удаления панели её никто не вызывает.
- `sim/series.gd`: у строк рейтинга нет `view`, `privacy`, `quality`; `key = worst*1000000 + successes*10000`; удалены `quality()`, `tune()`, `tuned`, `finalists`, `visibility_cache`. Для всех трёх тел берётся `training_best`.
- `sim/presentation.gd`: сцены `SILVER` больше нет; `REVEAL=11, WINNER=12, FINALE=13`, 14 сцен, 280 с.

**Последствие, о котором нужно сказать в README:** раньше М и Ж подбирались по баллам, теперь по нагрузке, как манекен 75 кг. Женский профиль у берёзы до Т15 получает 31/32 вместо 32/32. Это следствие правила подбора, а не ошибка расчёта.

- [ ] **Step 1: Изменить тесты**
  - Новый `test_terrain.gd` (добавить в быстрый набор), допуск 1e-6: `ground(0,0)=0`; `ground(1,0.5)=0.00837629869186`; `ground(-2,1)=-0.30124391784451`; `ground(3,-2.5)=-1.33243502270217`; `ground(0.3,4)=-1.54827920485198`.
  - `test_ui.gd`: `KEY_V` → параметры, `camera.position` и `ui.visible` не изменились.
  - `test_flight.gd`: блок `toggle_sight`/`switch` заменить на `lab.toggle_pelvis()` и `check(not panel.visible and lab.pelvis.visible,"switch")`.
  - `test_series.gd`: удалить проверки `privacy tie break`, `quality bounds`, `score bounds` и сравнение `quality` после возврата профиля. Добавить: `check(s.poses.slice(1).all(func(r): return Series.place(s.poses,s.poses.find(r))==2),"shared second place")`.
  - `golden/rating.json`: добавить тела 1 и 2. Тело 1 совпадает с телом 0 полностью. Тело 2:

| Техника | 0° | 45° | 90° | 135° | 180° |
|---|---|---|---|---|---|
| Без опоры | 60,46,8 · 16/9 | то же | то же | то же | то же |
| Ствол | 60,28,8 · 16/15 | 40,28,8 · 16/12 | 60,28,8 · 15/9 | 60,28,8 · 16/9 | 60,28,8 · 16/9 |
| Упор спереди | 60,46,0 · 16/9 | 60,28,8 · 16/9 | 60,28,8 · 16/9 | 60,46,0 · 16/9 | 60,46,0 · 16/9 |
| Упор сзади | 50,10,8 · 13/9 | 50,10,8 · 16/9 | 40,10,8 · 16/9 | 50,10,8 · 16/9 | 50,10,8 · 15/9 |

  - `test_profiles.gd`: победитель `mode==1`; успехи 32 (М) и 31 (Ж); поза `[0,40,46,-8]` и `[0,60,28,8]`; усилие 330 и 147.
  - `test_presentation.gd`: 14 сцен, 280 с; при `REVEAL` вызвать новую `p.revealed(i, local)` для `i` от 0 до 3 → `[false,true,true,true]`; при `WINNER`, `local=5` → все `true`.

- [ ] **Step 2:** Run: `python run_tests.py terrain ui flight presentation` → FAIL.

- [ ] **Step 3: Рельеф.** Создать `terrain.gd`, подключить в `mountains.gd:16`. Удалить `sight.gd`, `sight_panel.gd`, `test_sight.gd`, убрать `sight` из `run_tests.py`. Run: `python run_tests.py terrain` → PASS.

- [ ] **Step 4: `sim/main.gd`.** Убрать `sight`, `sight_button`, `saved_projection`, `toggle_sight()`, обработку `KEY_V` и стрелок, ветку в `update_camera()`. Кнопки «Таз и углы», «Презентация», «Камера» сдвинуть влево на 174.

- [ ] **Step 5: `sim/series.gd`.** Сделать по блоку Interfaces. `enrich()` сохраняет сигнатуру (её переопределяет `test_strength.gd`) и добавляет только траектории. Из CSV испытаний убрать «Панорама %», «Приватность %», «Точек с видимостью из 9»; из итогового — «Панорама %», «Приватность %», «Баллы из 100».

- [ ] **Step 6: `sim/ranking.gd`.** Убрать столбцы «Вид», «Скрыто», «Баллы» в обеих таблицах. Нижняя строка: «При равных успехах место делится    •    L на склоне — траектории». В сравнении профилей: «Сначала сравниваем худший грунт, затем сумму успехов. При равенстве место делится.»

- [ ] **Step 7: `sim/presentation.gd`.**
  - Убрать `trail`, `restore_sight`, врезку в сцене 5, слова «Вид / Приватность / Баллы» (вместо них сразу груз, скат, струя), столбец «Баллы» в таблице профилей.
  - Добавить `func revealed(i: int, local: float) -> bool`: в `GRID` всегда `true`; в `REVEAL` — место не первое; в `WINNER` — всё, кроме первого места, а первое с `local>=3`.
  - Строку про наклон берёзы собирать из результата, а не писать «46° и 28°».
  - Тексты: сцена `RULES` — «Сначала худший грунт, затем сумма успехов. При равенстве место делится.»; низ таблицы — «При равном результате на худшем грунте и равной сумме успехов место делится.»

- [ ] **Step 8: `strength_report.py`.** Отчёт читает удалённые столбцы и целиком переделывается в Т16. В начало `verify()` добавить проверку `summary[0][18] == "Панорама %"` с сообщением «Формат рейтинга изменился, отчёт обновляется в Т16». Файлы `build/strength.*` не менять.

- [ ] **Step 9: README.** Удалить раздел «Вид и приватность», строку клавиши V, пункт 5 методики и упоминания баллов. Обновить шпаргалку: убрать 1:40 про прохожих и серебро валуна, показ 4:40. Добавить абзац о подборе М и Ж (см. «Последствие»). У раздела про силу рук отметить, что данные получены прежней версией и пересчитываются в Т16.

- [ ] **Step 10:** Run: `git grep -niE "privacy|panorama|sight|приватн" -- sim` → пусто. Run: `git grep -n "KEY_V\|toggle_sight" -- "*.gd"` → пусто, кроме новой проверки в `test_ui.gd`.

- [ ] **Step 11:** Run: `python run_tests.py`, затем `python run_tests.py --full` → код 0; решатель сошёлся без `--update`. Полный набор обновит `build/ranking.csv`, `men.csv`, `women.csv`, `series.csv` и протоколы: проверить, что изменились только удалённые столбцы, позы М и Ж и места, затем включить их в коммит.

- [ ] **Step 12: Посмотреть глазами.** Запустить приложение и F5. Проверить: в шапке и панелях нет дыр на месте кнопок, рельеф прежний, в награждении видны три вторых места, на экране нет чисел с приватностью.

- [ ] **Step 13:** Коммит: `feat!: remove trail visibility and panorama scoring`.
