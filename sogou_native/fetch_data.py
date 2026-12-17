"""Download the reference word lists the checking tools use.

    python sogou_native/fetch_data.py

Sources: SymSpell frequency_dictionary_en_82_765.txt (MIT), rime-ice en_dicts/en.dict.yaml and
cn_dicts/8105.dict.yaml (GPL-3.0). They are fetched rather than committed so this repository does
not redistribute them.
"""

import sys
import urllib.request
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"
FILES = {
    "frequency_dictionary_en_82_765.txt":
        "https://raw.githubusercontent.com/wolfgarbe/SymSpell/master/SymSpell/frequency_dictionary_en_82_765.txt",
    "en.dict.yaml":
        "https://raw.githubusercontent.com/iDvel/rime-ice/main/en_dicts/en.dict.yaml",
    "8105.dict.yaml":
        "https://raw.githubusercontent.com/iDvel/rime-ice/main/cn_dicts/8105.dict.yaml",
}


def main():
    DATA.mkdir(exist_ok=True)
    for name, url in FILES.items():
        dest = DATA / name
        print(f"Downloading {url}")
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                body = r.read()
        except Exception as e:
            print(f"  failed: {e}")
            print(f"  download it in a browser and save it as {dest}")
            return 1
        dest.write_bytes(body)
        print(f"  saved {dest} ({len(body):,} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
