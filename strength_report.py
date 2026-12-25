"""Build the fixed-pose report from the two sweeps in test_strength.gd."""
import csv
import json
from collections import Counter
from pathlib import Path

BUILD = Path(__file__).resolve().parent / "build"
ROOT = BUILD / "sweep"
CAPS = range(10, 751, 10)
BODIES = ("База", "М", "Ж")
SITES = ("Открытый склон", "Берёза", "Гладкий валун", "Шершавый валун", "Валун с выемками")
WEATHER = ("Сухо", "Мокро", "Грязь", "Худшая погода")
SCENARIOS = {
    "base": "Исходные условия",
    "ankle35": "Голеностоп 35°", "ankle45": "Голеностоп 45°",
    "palm0": "Трение ладоней 0", "palm1": "Трение ладоней 1",
    "hook0": "Зацеп всех валунов 0 Н", "hook175": "Зацеп всех валунов 175 Н",
    "hook350": "Зацеп всех валунов 350 Н", "grip50": "Хват за ствол 50%",
    **{f"mu{x}": f"Трение подошв {x/100:.2f}".replace(".", ",") for x in (15, 30, 50, 70, 80)},
    "load50": "Нагрузка и обувь 50/50", "load90": "Нагрузка и обувь 90/10",
    "jet10": "Угол струи +10°", "jet-10": "Угол струи −10°",
}


def verdict(values):
    tree = values[1]
    other = max((x for i, x in enumerate(values) if i != 1 and x is not None), default=None)
    if tree is None:
        return "Нет диапазона" if other is None else "Только альтернатива"
    if other is None:
        return "Только берёза"
    if abs(tree - other) <= 5:
        return "Ничья"
    return "Берёза" if tree > other else "Альтернатива"


def validate(coarse, fine, reference):
    for series in (coarse, fine):
        if len(series) != len(CAPS) or sorted(series) != series or not all(-1 <= v <= 450 for v in series):
            raise ValueError("Неполная или немонотонная кривая")
    if coarse[CAPS.index(350)] != reference:
        raise ValueError("Расхождение с рейтингом при 350 Н")
    if any((x < 0) != (y < 0) or abs(x-y) > 1 for x, y in zip(coarse, fine)):
        raise ValueError("Уменьшение шага изменило результат")


def read(name):
    return json.loads((ROOT / name).read_text(encoding="utf-8"))


def degree(tick):
    return None if tick is None else tick / 10


def pack():
    curves, original = {}, {}
    delta = 0
    for b, stem in enumerate(("ranking", "men", "women")):
        with (BUILD / f"{stem}.csv").open(encoding="utf-8-sig", newline="") as src:
            for r in csv.DictReader(src, delimiter=";"):
                if r["Раздел"] != "Локации":
                    continue
                s, g = SITES.index(r["Локация"]), WEATHER.index(r["Погода"])
                data = read(f"{b}-{s}-{g}.json")
                if (data["body"], data["site"], data["g"]) != (b, s, g):
                    raise ValueError(("Профиль, локация или погода", stem, s, g))
                if (float(r["База Н"]), int(r["Порог %"]), int(r["Проб проверки"])) != (350, 90, 400):
                    raise ValueError(("Параметры серии", stem, s, g))
                for key, column in (("yaw", "Разворот °"), ("h", "Высота см"), ("lean", "Наклон °"),
                                    ("shift", "Смещение см"), ("mu", "Трение подошв"), ("hook", "Зацеп Н"),
                                    ("palm", "Трение ладоней")):
                    if data[key] != float(r[column]):
                        raise ValueError((stem, s, g, column))
                if (b, s, g) in curves or r["Профиль"] != BODIES[b] or r["Версия модели"] != "2.0":
                    raise ValueError((stem, s, g))
                validate(data["curve"], data["fine"], round(float(r["Надёжный °"])*10))
                delta = max(delta, max(abs(x-y) for x, y in zip(data["curve"], data["fine"])))
                curves[b, s, g] = data
                original[b, g, s] = int(r["Место по погоде"]), float(r["Надёжный °"])
                original[b, -1, s] = int(r["Место"]), float(r["Худший надёжный °"])

    def ticks(b, s, g, index, field="curve"):
        gs = range(3) if g == -1 else [g]
        value = min(curves[b, s, w][field][index] for w in gs)
        return None if value < 0 else value

    lines = [["Опыт", "Профиль", "Погода", "База Н", "Локация", "Надёжный °", "Шаг 0,5°", "Место",
              "Зацеп Н", "Сравнение", "Разворот °", "Высота см", "Наклон °", "Смещение см"]]
    groups = []
    for b in range(3):
        for g in (0, 1, 2, -1):
            points = []
            for i, cap in enumerate(CAPS):
                values = [ticks(b, s, g, i) for s in range(5)]
                label = verdict(values)
                points.append([cap, values, label])
                for s in range(5):
                    row = curves[b, s, max(g, 0)]
                    pose = [row["h"], row["lean"], row["shift"]] if g >= 0 else [""]*3
                    lines.append(["Сила", BODIES[b], WEATHER[g], cap, SITES[s], degree(values[s]),
                                  degree(ticks(b, s, g, i, "fine")), "", row["hook"], label, row["yaw"], *pose])
            groups.append(points)
            print(BODIES[b], WEATHER[g], dict(Counter(p[2] for p in points)))

    sens = read("sensitivity.json")
    places = {}
    lines[0].append("Балл в группе ничьей")
    for name, b, g, s, rank, angle, score in sens["places"]:
        key = name, b, g, s
        if key in places or name not in SCENARIOS or (b, g, s) not in original:
            raise ValueError(key)
        if name == "base" and (rank, angle) != original[b, g, s]:
            raise ValueError(("Проверка мест", key, rank, angle, original[b, g, s]))
        places[key] = rank, angle
        lines.append([SCENARIOS[name], BODIES[b], WEATHER[g], 350, SITES[s], angle, "", rank, "", "", "", "", "", "", score])
    if len(places) != len(original)*len(SCENARIOS) or len(sens["probes"]) != 45:
        raise ValueError("Неполный анализ чувствительности")
    if {(b, cap, hook) for b, cap, hook, _ in sens["probes"]} != {
        (b, c, h) for b in range(3) for c in (150, 350, 550) for h in (0, 87.5, 175, 262.5, 350)
    }:
        raise ValueError("Повтор или пропуск точки зацепа")
    probes = []
    for b, cap, hook, angle in sens["probes"]:
        tree = ticks(b, 1, 2, CAPS.index(cap))
        rock = None if angle is None else round(angle*10)
        label = verdict([rock, tree])
        probes.append([b, cap, hook, tree, rock, label])
        lines.append(["Зацеп спереди", BODIES[b], WEATHER[2], cap, SITES[4], angle, "", "", hook, label,
                      *[curves[b, 4, 2][k] for k in ("yaw", "h", "lean", "shift")]])
    edges = read("edges.json")
    if {(e["body"], e["base"]) for e in edges} != {(b, c) for b in range(3) for c in (150, 350, 550)}:
        raise ValueError("Неполная проверка зацепа")
    for e in edges:
        b, cap = e["body"], e["base"]
        tree = ticks(b, 1, 2, CAPS.index(cap))
        if e["tree"] != degree(tree):
            raise ValueError(("Не совпала берёза", e))
        if tree is None:
            continue
        limit = e["percent"]
        tested = {int(percent): (None if x is None else round(x*10)) for percent, x in e["ticks"].items()}
        end = 101 if limit is None else limit
        if not {i for i in (end-1, end) if 0 <= i <= 100}.issubset(tested):
            raise ValueError(("Нет границы зацепа", e))
        for percent, rock in sorted(tested.items()):
            if (rock is not None and rock >= tree-5) != (percent >= end):
                raise ValueError(("Нарушена монотонность зацепа", e))
            lines.append(["Граница на грязи", BODIES[b], WEATHER[2], cap, SITES[4], degree(rock), "", "",
                          percent*3.5, verdict([rock, tree]), *[curves[b, 4, 2][k] for k in ("yaw", "h", "lean", "shift")]])
    payload = dict(edges=edges, groups=groups, names=SCENARIOS, sites=SITES, probes=probes, places=sens["places"], delta=delta)
    for row in lines:
        if len(row) == len(lines[0])-1:
            row.append("")
        if len(row) != len(lines[0]):
            raise ValueError(("Неверное число столбцов", row))
    return lines, payload


def main():
    lines, data = pack()
    template = Path(__file__).with_name("strength_template.html").read_text(encoding="utf-8")
    page = template.replace("__DATA__", json.dumps(data, ensure_ascii=False, separators=(",", ":")))
    with (BUILD / "strength.csv").open("w", encoding="utf-8-sig", newline="") as out:
        csv.writer(out, delimiter=";").writerows(lines)
    (BUILD / "strength.html").write_text(page, encoding="utf-8")
    print("PASS", len(lines)-1, "rows, max grid delta", data["delta"]/10)


if __name__ == "__main__":
    main()
