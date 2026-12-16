#!/usr/bin/env python3
"""Genera el content_backup del Test general tema 2 (Bloque 2, DAVANTE)."""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "content-packs" / "davante" / "OpoTest-Bloque2-Test-General-Tema2-Final.json"
QUESTIONS_SRC = ROOT / "content-packs" / "davante" / "bloque2-test-general-tema2-questions.json"

TITLE_FINALS = "9160"
CHAPTER_B1 = "9161"
CHAPTER_B2 = "9162"
CHAPTER_B3 = "9163"  # reservado (sin tests); convención 9160 + N
TEST_ID = "926200"
LAW_ID = "62"


def load_questions() -> list[dict]:
    data = json.loads(QUESTIONS_SRC.read_text(encoding="utf-8"))
    return data["questions"]


def build_test_payload(questions: list[dict]) -> dict:
    items = []
    for i, q in enumerate(questions, start=1):
        items.append(
            {
                "order": str(i),
                "q": {
                    "text_es": q["text"],
                    "answer1_es": q["answers"][0],
                    "answer2_es": q["answers"][1],
                    "answer3_es": q["answers"][2],
                    "answer4_es": q["answers"][3],
                    "solution": str(q["solution"]),
                    "textClarification_es": q.get("clarification", ""),
                },
            }
        )
    return {
        "test": {
            "id": TEST_ID,
            "name": "Test general tema 2",
            "type": "exam",
            "idLaw": LAW_ID,
            "idTitle": TITLE_FINALS,
            "idChapter": CHAPTER_B2,
            "idSection": "",
            "idArticle": "",
            "index": "1",
            "q": {"1": items},
        }
    }


def main() -> None:
    questions = load_questions()
    if len(questions) != 60:
        raise SystemExit(f"Se esperaban 60 preguntas, hay {len(questions)}")

    pack = {
        "app": "opotest",
        "kind": "content_backup",
        "version": 1,
        "merge": True,
        "assign_orphan_exams_to_chapter_id": CHAPTER_B1,
        "assign_orphan_exams_law_id": LAW_ID,
        "laws": [
            {
                "id": LAW_ID,
                "law_id": LAW_ID,
                "code": "DAVANTE",
                "name": "DAVANTE",
                "order_idx": 32,
                "payload": {"id": LAW_ID, "code": "DAVANTE"},
            }
        ],
        "titles": [
            {
                "id": TITLE_FINALS,
                "law_id": LAW_ID,
                "code": "Exámenes finales",
                "name": "Exámenes finales",
                "order_idx": 5,
                "payload": {
                    "title": {
                        "id": TITLE_FINALS,
                        "idLaw": LAW_ID,
                        "code": "Exámenes finales",
                        "name_es": "Exámenes finales por bloque",
                        "order": "5",
                    },
                    "arChapters": [
                        {
                            "id": CHAPTER_B1,
                            "idTitle": TITLE_FINALS,
                            "code": "Bloque 1",
                            "name_es": "Temario Bloque 1",
                            "order": "1",
                        },
                        {
                            "id": CHAPTER_B2,
                            "idTitle": TITLE_FINALS,
                            "code": "Bloque 2",
                            "name_es": "Temario Bloque 2",
                            "order": "2",
                        },
                        {
                            "id": CHAPTER_B3,
                            "idTitle": TITLE_FINALS,
                            "code": "Bloque 3",
                            "name_es": "Temario Bloque 3 (reservado)",
                            "order": "3",
                        },
                    ],
                    "qByTitle": {
                        TITLE_FINALS: {"mainLevel": [], "subLevel": []},
                    },
                    "qByChapter": {
                        CHAPTER_B1: {"mainLevel": [], "subLevel": []},
                        CHAPTER_B2: {"mainLevel": [TEST_ID], "subLevel": []},
                        CHAPTER_B3: {"mainLevel": [], "subLevel": []},
                    },
                },
            }
        ],
        "tests": [
            {
                "id": TEST_ID,
                "law_id": LAW_ID,
                "title_id": TITLE_FINALS,
                "chapter_id": CHAPTER_B2,
                "source": "official",
                "payload": build_test_payload(questions),
            }
        ],
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(pack, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Escrito {OUT} ({len(questions)} preguntas)")


if __name__ == "__main__":
    main()