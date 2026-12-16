# Packs DAVANTE (TAI)

## Test general tema 2 — Bloque 2

| Archivo | Uso |
|---------|-----|
| `bloque2-test-general-tema2-questions.json` | Fuente editable (60 preguntas) |
| `OpoTest-Bloque2-Test-General-Tema2-Final.json` | Importar en **Configuración → Copias → Importar contenido** |

Regenerar el pack tras editar preguntas:

```bash
python3 scripts/build-bloque2-final-exam-pack.py
```

El pack crea el título **Exámenes finales** (`9160`) con capítulos:

| Capítulo | ID | Contenido |
|----------|-----|-----------|
| Bloque 1 | `9161` | Exámenes finales del temario 1 (huérfanos migrados al importar) |
| Bloque 2 | `9162` | Test `926200` — Test general tema 2 (60 preg.) |
| Bloque 3 | `9163` | Reservado (vacío; añadir tests futuros aquí) |

Convención para más bloques: capítulo `9160 + N`, `code`: `Bloque N`, `order`: `N`. Constantes en `app/lib/utils/exam_final_catalog.dart`.

Tras editar preguntas revisadas (`Test_Bloque_2_001.md`):

```bash
python3 scripts/apply-exam-revision-md.py content-packs/davante/Test_Bloque_2_001.md content-packs/davante/bloque2-test-general-tema2-questions.json
python3 scripts/build-bloque2-final-exam-pack.py
```