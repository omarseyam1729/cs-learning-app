# Writing a content pack

A pack is a folder of JSON files. This page is everything you, or an AI tool, need to write one.

```
content/packs.json              which packs ship with the app
content/os/pack.json            title, version, lesson order
content/os/lessons/*.json       one file per lesson
content/os/questions/*.json     questions, used by lessons through their id
content/os/glossary.json        words and meanings
```

Check your work after every change. Mistakes are reported with the file and field:

```sh
dart run tool/validate_content.dart
```

For a new pack, also add its name to `content/packs.json` and its folders to `assets:` in `pubspec.yaml`.

## Rules for all files

- **Long text** can be one string or a list of lines. An empty line starts a new paragraph.
- **Text marks:** `**bold**`, `*italic*`, `` `code` ``, `## Heading`, `- item`, `1. item`, and ``` fences for output.
- **Colours:** `green`, `blue`, `red`, `grey`, `amber`, `purple`.
- **Ids** start with the pack id, such as `os.scheduler` and `os.q.race`. Progress is stored under them, so never change an id once you have used it. Text can change freely.
- **Unknown fields** give a warning. Start a field name with `_` to leave yourself a note.

## pack.json

```json
{
  "formatVersion": 1,
  "id": "os",
  "version": 1,
  "title": "All the Way Down",
  "subtitle": "Operating systems, from Python to the chip.",
  "color": "blue",
  "questions": ["questions/programs-and-kernel.json"],
  "glossary": "glossary.json",
  "groups": [
    { "title": "Inside the kernel", "color": "blue", "lessons": ["lessons/05-sharing-the-cpu.json"] }
  ]
}
```

Raise `version` when you change a pack.

## Lessons

```json
{
  "id": "os.scheduler",
  "title": "Sharing the CPU",
  "tag": "the scheduler",
  "summary": "One or two sentences under the title.",
  "minutes": 7,
  "needs": ["os.kernel"],
  "blocks": []
}
```

### Blocks

| Type | Fields | Use |
|---|---|---|
| `text` | `md` | Reading |
| `callout` | `style`, `md`, `title`? | `note`, `key` (one big sentence), `misconception`, `deeper`, `depth` (the “hi” boxes) |
| `code` | `code`, `output`?, `highlight`?, `caption`? | `output: true` is drawn dark. `highlight` lists line numbers from 1 |
| `table` | `head`, `rows`, `caption`? | Two or three columns fit a phone |
| `compare` | `left`, `right`, `caption`? | Each side has `title` and `md`. For x86 against ARM |
| `layers` | `rows`, `caption`? | Rows with `label`, `note`?, `color`?. No colour makes a gap |
| `bars` | `rows`, `log`?, `caption`? | Rows with `label`, `value`, `display`, `color`? |
| `question` | `ref` | A question by id, or write it in place under `question` |
| `sim` | `sim`, `config`, `title`?, `goal`?, `caption`? | An interactive simulation, below |

`?` marks optional fields. A block type this version doesn't know shows a short message, and the rest of the lesson works.

## Questions

Every question has `id`, `type`, `prompt` and `explain` (for `recall`: `answer` instead of `explain`).

| Type | Extra fields |
|---|---|
| `choice` | `options`, `answer` such as `"C"` |
| `multi` | `options`, `answers` such as `["A", "C"]` |
| `number` | `answer`, `tolerance`?, `unit`? |
| `order` | `items` in the right order. The app shuffles them |
| `line` | `code` as a list of lines, `answers` as line numbers from 1 |
| `recall` | None. The learner thinks, reveals the answer, and grades themselves |

## Simulations

JSON configures a simulation. A new *kind* of simulation needs Dart: a model, a painter, and a line each in `lib/sims/checks.dart` and `lib/sims/sim_view.dart`.

### `scheduler`

```json
{
  "cores": 1,
  "sliceMs": 4,
  "timer": true,
  "tasks": [
    { "name": "A" },
    { "name": "B", "nice": 5 },
    { "name": "C", "runMs": 2, "sleepMs": 8 },
    { "name": "D", "quotaMs": 20, "periodMs": 100 }
  ]
}
```

One or two cores, up to six tasks. Without `runMs` a task is an endless loop. `quotaMs` is a CPU limit per period.

### `threads`

```json
{
  "shared": { "counter": 7 },
  "locks": ["m"],
  "memory": "sc",
  "threads": [
    { "name": "A", "code": ["lock m", "# counter++", "load r1, counter", "add r1, 1", "store counter, r1", "unlock m"] },
    { "name": "B", "code": ["atomic_add counter, 1"] }
  ],
  "expect": "counter == 9",
  "show": ["counter"]
}
```

Up to three threads. Each line is one step that can't be interrupted. The app can try every ordering, so keep programs short.

| Instruction | Meaning |
|---|---|
| `mov r1, 5` `add r1, r2` `sub r1, 1` | Work on registers |
| `load r1, x` `store x, r1` | Read and write shared memory |
| `load.acq r1, x` `store.rel x, 1` | The same with acquire and release order |
| `atomic_add x, 1` | Read, add and write in one step |
| `cas r1, x, 0, 1` | If x is 0 make it 1. `r1` becomes 1 if it worked |
| `fence` | Wait until your stores are visible |
| `lock m` `unlock m` | A mutex that sleeps |
| `wait c, m` `signal c` `broadcast c` | Condition variables |
| `jmp again` `beq r1, 0, again` `bne …` `blt …` | Jump to a line written `again:` |
| `# text` | A caption, not a step |

- `memory` is `sc` (stores land at once), `tso` (x86: a first-in first-out store buffer) or `arm` (stores may leave the buffer out of order). Real ARM chips may also reorder loads, which the lab doesn't show.
- `expect` is the condition for a correct ending. Use variables, or registers as `A.r1`, with `==` `!=` `<` `>` `<=` `>=`, `&&` and `||`.
- `show` lists what to print for each ending. It defaults to all shared variables.
