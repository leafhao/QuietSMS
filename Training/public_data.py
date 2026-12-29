"""Local-only evaluation inputs. Do not ship these files, examples or personal data."""

from pathlib import Path
import argparse, hashlib, subprocess

BASE = Path(__file__).resolve().parents[1] / "build" / "qa"
FILES = {
    "test1.txt": (
        "hmy88cc/Garbage-SMS-Classifier-Agent-Based-on-Hugging-Face-Ecosystem/a52ad589b23b855cbcc5a4e7ce3c2c2923c16e73/%E6%B5%8B%E8%AF%95%E9%9B%86.txt",
        11825993,
    ),
    "test2.txt": (
        "cctsao2000/NLP-ChineseSpamSMSClassification/bde80af2f479eb64f5d54b5a7931a52dba1c7d65/mudou_spam_test.txt",
        520014,
    ),
    "public_train.txt": (
        "hrwhisper/SpamMessage/754d3a74c626770a8812b62563ae457832242ea1/data/%E5%B8%A6%E6%A0%87%E7%AD%BE%E7%9F%AD%E4%BF%A1.txt",
        58212042,
    ),
    "mud_train.txt": (
        "shaonianruntu/Spam-Message-Classification/cf1352b79498505fcbe05384a208e34866d095c0/mudou_spam.train",
        4169264,
    ),
}


def validate(name):
    path = BASE / name
    if not path.exists() or path.stat().st_size != FILES[name][1]:
        raise ValueError(f"Check local input {name}. See public_data.py --fetch.")
    checksums = Path(__file__).with_name("sources.json")
    if checksums.exists():
        import json

        if hashlib.sha256(path.read_bytes()).hexdigest() != json.loads(checksums.read_text())[name]:
            raise ValueError("Incorrect source snapshot " + name)
    return path


def rows(name):
    with validate(name).open(encoding="utf-8-sig") as f:
        for line in f:
            fields = line.rstrip("\r\n").split("\t")
            if len(fields) > 1 and fields[0] in {"0", "1"} and fields[1]:
                yield fields[1], int(fields[0])


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--fetch", action="store_true")
    args = parser.parse_args()
    BASE.mkdir(exist_ok=True, parents=True)
    for name, (loc, size) in FILES.items():
        p = BASE / name
        if args.fetch and not p.exists():
            with p.with_suffix(".part").open("wb") as tmp:
                import os

                os.fchmod(tmp.fileno(), 0o600)
                subprocess.run(
                    [
                        "curl",
                        "-fsSL",
                        "--retry",
                        "2",
                        "--max-time",
                        "900",
                        "https://raw.githubusercontent.com/" + loc,
                    ],
                    stdout=tmp,
                    check=True,
                )
            p.with_suffix(".part").replace(p)
        print(name, validate(name).stat().st_size)
