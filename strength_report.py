"""Run after test_series.gd and test_strength.gd from the project directory."""
import csv
import json
from pathlib import Path

BUILD = Path(__file__).resolve().parent / "build"
ROOT = BUILD / "strength"
CAPS = range(10, 751, 10)


def read(path):
    with path.open(encoding="utf-8-sig", newline="") as src:
        return list(csv.reader(src, delimiter=";"))


def verify(cap, profile):
    stem = f"{cap}-{profile}"
    summary = read(ROOT / (stem + ".csv"))
    if cap in (10, 350):
        reference = f"low-{profile}" if cap == 10 else ["men", "women"][profile-1]
        assert summary == read(BUILD / (reference + ".csv")), stem
    trials = read(ROOT / (stem + "-trials.csv"))[1:]
    limit = cap * (1 if profile == 1 else .52)
    assert len(summary) == 28 and len(trials) == 1920
    last = None
    for i, row in enumerate(summary[8:]):
        block = trials[96*i:96*(i+1)]
        assert abs(float(row[8]) - limit) < 1e-6
        for j, t in enumerate(block):
            assert t[1:3] == row[2:4] and int(t[8]) == j % 16 * 2
            assert t[6] == ["Сухо", "Мокро"][j//16 % 2]
            assert t[13] != "Ошибка расчёта" and t[5] == row[8]
            if j >= 32:
                assert t[9:13] == row[4:8]
            if t[13] == "Успех":
                assert float(t[14]) <= limit + .00051
            elif t[13] == "Лимит рук":
                assert float(t[14]) >= limit - .00051
        counts = [sum(t[13] == "Успех" for t in block[j:j+16]) for j in range(0, 96, 16)]
        assert counts[4:] == list(map(int,row[9:11]))
        assert [sum(counts[k:k+2]) for k in (0,2,4)] == list(map(int,row[14:17]))
        key = (min(counts[4:]), int(row[16]), float(row[20] or -1))
        assert last is None or last >= key
        last = key
    for group, col in [(summary[1:4],2), (summary[4:8],3)]:
        assert len({r[col] for r in group}) == len(group)
        for r in group:
            assert r[2:] == next(t[2:] for t in summary[8:] if t[col] == r[col])
    return summary


def main():
    data = {}
    lines = []
    for cap in CAPS:
        data[cap] = []
        for profile in (1, 2):
            rows = verify(cap, profile)
            data[cap].append([[r[k] for k in [1,2,3,4,5,6,7,8,9,10,16,20,13]] for r in rows[1:8]])
            lines.extend([[cap] + row for row in rows[1:]])
    with (BUILD / "strength.csv").open("w",encoding="utf-8-sig",newline="") as out:
        writer = csv.writer(out,delimiter=";")
        writer.writerow(["База Н"]+rows[0])
        writer.writerows(lines)
    template = Path(__file__).with_name("strength_template.html").read_text(encoding="utf-8")
    (BUILD / "strength.html").write_text(template.replace("__DATA__",json.dumps(data,ensure_ascii=False)),encoding="utf-8")
    print("PASS",len(lines),"rows, 288000 trial records")


if __name__ == "__main__":
    main()
