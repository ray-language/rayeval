# rayeval

Tests para prompts y agentes, escrito en [raylang](https://github.com/ray-language/raylang) sobre
los paquetes [`llm`](https://github.com/ray-language/llm) y
[`agent`](https://github.com/ray-language/agent). Una suite en TOML dice qué se le pregunta al
modelo y qué tiene que cumplir la respuesta. rayeval la ejecuta contra uno o varios modelos, en
paralelo y con repeticiones, y dice qué pasó, qué falló y qué empeoró desde la última vez.

```toml
[suite]
name = "raycode basics"
system = "Answer briefly."
judge = "big"

[targets.big]
dialect = "anthropic"
base_url = "http://127.0.0.1:4100"      # raymodelgate: el gateway tiene la clave del proveedor
model = "claude-opus-5-5"
key_env = "RAYMODELGATE_TOKEN"

[targets.local]
preset = "ollama"
model = "llama3.2"

[tools.add]
description = "Adds two integers"
schema = '{"type":"object","properties":{"a":{"type":"integer"},"b":{"type":"integer"}}}'
returns = "42"

[cases.arithmetic]
prompt = "What is 19 + 23? Use the tool."
tools = ["add"]          # el caso corre como un turno de `agent` con la herramienta simulada
calls = ["add"]          # herramientas que tiene que llamar, en ese orden
contains = ["42"]

[cases.explains]
prompt = "Explain recursion in one sentence."
rubric = "One sentence, correct, mentions a base case."
min_score = 4
max_output_tokens = 60
repeat = 3
```

## Qué comprueba

| Clave del caso | Qué pide |
|---|---|
| `contains`, `not_contains` | texto que aparece o no (sin distinguir mayúsculas) |
| `matches` | expresiones regulares (`std/regex`) |
| `json` | que la respuesta lleve un JSON válido (también dentro de un bloque cercado) |
| `tools`, `calls` | herramientas ofrecidas (simuladas: devuelven `returns`) y las que tiene que llamar, en orden |
| `rubric`, `min_score` | un modelo juez puntúa de 1 a 5 contra la rúbrica; por debajo de `min_score` falla |
| `max_output_tokens` | un tope de longitud |
| `repeat` | N intentos; el caso pasa si pasan todos (mide un modelo que no siempre contesta igual) |

## Casetes: grabar una vez, reproducir siempre

```
rayeval run suite.toml --record cassettes/    # contra los modelos de verdad; guarda cada respuesta
rayeval run suite.toml --replay cassettes/    # sin red, sin claves, sin coste: determinista
```

Un servidor por modelo se pone entre `llm` y el proveedor. Al grabar reenvía la petición y guarda
la respuesta en un archivo con el nombre de la petición (SHA-256 del modelo y del JSON canónico).
Al reproducir contesta desde esos archivos y nunca sale a la red; una petición que la suite no
hizo nunca es un error, no una llamada. Las claves pasan al proveedor al grabar y no se escriben.
No se guardan los 429 ni los 5xx. Una suite reproducida sirve de test de regresión en CI cuando
cambia el código que construye los prompts.

## Línea base

```
rayeval run suite.toml --json base.json         # todos los intentos, con texto, tokens y nota
rayeval run suite.toml --baseline base.json     # sale 1 solo si algo que pasaba ahora falla
```

`--md report.md` escribe la tabla y los fallos en Markdown.

## Uso

```
make build
make demo           # la suite de examples/ contra el modelo falso (puerto 47811)
make test           # 11 tests en la VM
make test-native    # los mismos, como binarios nativos
./rayeval check suite.toml
./rayeval fake examples/rules.json 0     # un modelo de reglas (dialecto OpenAI) para probar suites
```

El modelo falso contesta por reglas (`examples/rules.json`) según el último mensaje, así que da lo
mismo en qué orden pregunten los trabajadores.

## Estado

| | |
|---|---|
| raylang | 1.27.134 · `llm` 0.2.2 · `agent` 0.2.2 · `net` 0.18.3 |
| Tests | 11/11 VM y nativo (8 unitarios, 3 de extremo a extremo contra el modelo falso) |
| Binario nativo | `make demo` 4/4; y a través de raymodelgate (dialecto Anthropic): grabar, parar el gateway y el proveedor, reproducir igual, línea base sin regresiones, coste anotado en el gateway |
| Modelo real | sin probar todavía |

Lo que viene: informe en raysite, casos con varias vueltas de conversación, comparar dos modelos
caso a caso, y salida estructurada en el juez cuando `llm` la tenga (#598).

## Hallazgos de dogfood

En `../findings/open/rayeval-1.27.134.md`:

- **#596 [B]** Nativo: una función propia llamada `write` choca con la `write` de libc del runtime
  cuando el programa usa señales o procesos (aquí llega por `agent` → `mcp`). `ray check --native`
  no lo ve; falla rustc.
- **#597 [E]** `net/webserver` imprime «listening on port N» en stdout siempre, también con
  `serve_on` y `quiet()`: ensucia la salida de una CLI que sirve por dentro.
- **#598 [E]** `llm` no tiene salida estructurada: el juez pide JSON en el texto y lo busca a mano.

Lo que funcionó a la primera: `agent` con herramientas simuladas y `on_event` para saber qué se
llamó; `@derive(ToJson)` para los resultados; un `Channel` de trabajos con N fibras; y servir y
consumir HTTP en el mismo proceso (casetes y modelo falso) en VM y en nativo.
