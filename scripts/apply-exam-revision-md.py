#!/usr/bin/env python3
"""Aplica un MD de revisión (formato bloque2) al JSON de preguntas DAVANTE."""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

LETTER_TO_NUM = {"A": 1, "B": 2, "C": 3, "D": 4}


def parse_revision_md(text: str) -> list[dict]:
    parts = re.split(r"\n## Pregunta (\d+)\n", text)
    if parts[0].startswith("#"):
        parts = parts[1:]  # skip preamble; first chunk is num
    questions = []
    i = 0
    while i < len(parts) - 1:
        num = int(parts[i])
        body = parts[i + 1]
        i += 2
        if num != len(questions) + 1:
            raise ValueError(f"Orden inesperado: esperaba {len(questions) + 1}, vi {num}")

        # Split enunciado / opciones
        opt_match = re.search(r"\n- \*\*A\.\*\* ", body)
        if not opt_match:
            raise ValueError(f"Pregunta {num}: sin opciones A")
        enunciado = body[: opt_match.start()].strip()
        rest = body[opt_match.start() + 1 :]  # drop leading newline

        answers = ["", "", "", ""]
        for line in rest.splitlines():
            m = re.match(r"- \*\*([A-D])\.\*\* (.*)", line)
            if m:
                answers[LETTER_TO_NUM[m.group(1)] - 1] = m.group(2).strip()
                continue
            if line.startswith("**Respuesta correcta:**"):
                break
        if not all(answers):
            raise ValueError(f"Pregunta {num}: faltan opciones")

        resp_m = re.search(r"\*\*Respuesta correcta:\*\*\s*([A-Da-d])", body)
        if not resp_m:
            raise ValueError(f"Pregunta {num}: sin respuesta correcta")
        solution = LETTER_TO_NUM[resp_m.group(1).upper()]

        notes_m = re.search(
            r"\*\*Notas aclaratorias:\*\*\s*(.*?)(?:\n---|\Z)",
            body,
            re.DOTALL,
        )
        clarification = ""
        if notes_m:
            clarification = notes_m.group(1).strip()
            if clarification in ("—", "-", "–"):
                clarification = ""

        questions.append(
            {
                "text": enunciado,
                "answers": answers,
                "solution": solution,
                "clarification": clarification,
            }
        )
    return questions


def main() -> None:
    if len(sys.argv) != 3:
        print(f"Uso: {sys.argv[0]} <revision.md> <questions.json>", file=sys.stderr)
        sys.exit(1)
    md_path = Path(sys.argv[1])
    json_path = Path(sys.argv[2])
    parsed = parse_revision_md(md_path.read_text(encoding="utf-8"))
    if len(parsed) != 60:
        raise SystemExit(f"Se esperaban 60 preguntas, hay {len(parsed)}")

    data = json.loads(json_path.read_text(encoding="utf-8"))
    old = data.get("questions", [])
    if len(old) != 60:
        raise SystemExit(f"JSON tenía {len(old)} preguntas")

    changes = []
    for i, (o, n) in enumerate(zip(old, parsed), start=1):
        delta = []
        if o.get("text") != n["text"]:
            delta.append("enunciado")
        if o.get("answers") != n["answers"]:
            delta.append("opciones")
        if o.get("solution") != n["solution"]:
            delta.append(f"solución {o.get('solution')}→{n['solution']}")
        if (o.get("clarification") or "").strip() != n["clarification"]:
            delta.append("notas")
        if delta:
            changes.append((i, delta))

    data["questions"] = parsed
    data["revised_from"] = md_path.name
    json_path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Actualizado {json_path} ({len(parsed)} preguntas)")
    print(f"Cambios en {len(changes)} preguntas:")
    for num, d in changes:
        print(f"  #{num}: {', '.join(d)}")


if __name__ == "__main__":
    main()