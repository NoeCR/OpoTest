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

El pack crea el título **Exámenes finales** con capítulos **Bloque 1** y **Bloque 2**, importa el test `926200` en Bloque 2 y reasigna al Bloque 1 los exámenes DAVANTE que no tengan bloque.