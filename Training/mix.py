import random, re
from collections import Counter
from public_data import rows


def family(text):
    # A second deduplication key removes punctuation, digits and Latin identifiers.
    han = re.sub("[^一-鿿]", "", text)
    return han if len(han) >= 5 else text


def mix(clean, generated, held):
    excluded = {family(x) for x in held}
    for name in ["test1.txt", "test2.txt"]:
        for body, _ in rows(name):
            excluded.add(family(clean(body)))
    selected = {}
    categories = Counter()
    for source, negative, positive in [("mud_train.txt", 6000, 8000), ("public_train.txt", 85000, 50000)]:
        groups = [[], []]
        for body, y in rows(source):
            text = clean(body)
            if not (5 <= len(text) <= 450):
                continue
            key = family(text)
            if key in excluded:
                categories[source + " excluded"] += 1
                continue
            if key in selected:
                continue
            selected[key] = True
            groups[y].append(text)
        for y, limit in enumerate([negative, positive]):
            rng = random.Random(8031 + y)
            rng.shuffle(groups[y])
            for x in groups[y][:limit]:
                yield x, y, "mudou" if source == "mud_train.txt" else "public"
    print("Excluded incl test overlap", dict(categories), flush=True)
    for text, y in generated.items():
        if family(text) not in excluded and family(text) not in selected:
            yield text, y, "synthetic"


def strict_evaluation(clean, training, base):
    """Supplementary stress test. Drop duplicates, ambiguous keys and 12-character overlaps."""
    import os

    seen = {family(t) for t in training}
    chunks = {t[i : i + 12] for t in seen for i in range(len(t) - 11)}
    for name in ("test1.txt", "test2.txt"):
        selected = {}
        for body, y in rows(name):
            key = family(clean(body))
            if not key:
                continue
            if key in seen:
                raise AssertionError("Test contamination")
            if key in selected:
                if selected[key] and selected[key][0] != y:
                    selected[key] = None
                continue
            if not any(key[i : i + 12] in chunks for i in range(len(key) - 11)):
                selected[key] = (y, body)
        dest = base / ("strict-" + name)
        with dest.open("w") as f:
            os.fchmod(f.fileno(), 0o600)
            for entry in selected.values():
                if entry:
                    f.write("%d\t%s\n" % entry)
        print(dest.name, Counter(pair[0] for pair in selected.values() if pair), flush=True)
