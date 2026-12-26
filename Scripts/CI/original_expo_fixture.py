"""The retained Expo 58 provider capture, under the present extension target names.

The capture was recorded while the four extension targets were still called Maktabah…; the
fixture file stays as recorded, and only those four names are replaced when a test loads it.
"""
import base64
import json
from pathlib import Path
import re

FIXTURE = Path(__file__).resolve().parent / "fixtures/original-expo58-provider-generation.json"
EXTENSIONS = re.compile(r"Maktabah(Share|Action|SystemIntents|SpotlightPreview)\b")


def present(text):
    return EXTENSIONS.sub(r"Maayanot\1", text)


def packet():
    value = json.loads(present(FIXTURE.read_text(encoding="utf-8")))
    value["files_base64"] = {
        name: base64.b64encode(present(base64.b64decode(raw).decode()).encode()).decode()
        for name, raw in value["files_base64"].items()}
    return value
