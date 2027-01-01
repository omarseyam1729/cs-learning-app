# Writing a content pack

A pack is a folder of JSON files. This page is everything you, or an AI tool, need to write one.

```
content/packs.json              which packs ship with the app
content/os/pack.json            title, version, table of contents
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
- **Text marks:** `**bold**`, `*italic*`, `` `code` ``, `2^16` for powers, `## Heading`, `- item`, `1. item`, and ``` fences for output.
- **Symbols:** the font has `× ÷ − ± ≤ ≥ ≠ ≈ ∞ √ μ Ω ° · … ½ ¼`. It has no arrows, ticks or box drawing. Use words or a table.
- **Colours:** `green`, `blue`, `red`, `grey`, `amber`, `purple`.
- **Ids** start with the pack id, such as `os.scheduler` and `os.q.race`. Progress is stored under them, so never change an id once you have used it. Text can change freely.
- **Unknown fields** give a warning. Start a field name with `_` to leave yourself a note.

## pack.json

```json
{
  "formatVersion": 1,
  "id": "os",
  "version": 2,
  "title": "Operating systems",
  "subtitle": "From one line of Python down to the chip.",
  "color": "blue",
  "icon": "layers",
  "questions": ["questions/programs-and-kernel.json"],
  "glossary": "glossary.json",
  "groups": [
    {
      "title": "Scheduling",
      "lessons": [
        "lessons/09-taking-turns.json",
        { "id": "os.later", "title": "A lesson to write later", "covers": ["First topic", "Second topic"] }
      ]
    }
  ]
}
```

`groups` is the table of contents. Each entry is either the file of a finished lesson, or an object for one that isn't written yet. The app lists those too, and says what they will cover. A pack can start as nothing but a table of contents.

`icon` is one of `layers`, `network`, `chip`, `threads`, `code`, `book`. Raise `version` when you change a pack.

## Lessons

A lesson is a row of cards. The learner sees one at a time and taps **Next**.

```json
{
  "id": "os.scheduler",
  "title": "Taking turns",
  "minutes": 4,
  "needs": ["os.kernel"],
  "cards": [
    {
      "title": "One core, many threads",
      "blocks": [
        { "type": "text", "md": "A core can do one thing at a time." },
        { "type": "text", "wait": true, "md": "The **scheduler** makes it look like a hundred." }
      ],
      "more": [{ "type": "text", "md": "Detail for those who want it." }]
    }
  ],
  "remember": ["Blocked threads cost no CPU."]
}
```

- **`"wait": true`** on a block: it appears on the next tap, not with the card.
- **`"oneByOne": true`** on a `layers`, `table` or `bars` block: one row per tap.
- **`more`** sits behind a "Go deeper" button.
- **`remember`** is the last page: two or three sentences worth keeping.

### Writing a good card

- One idea per card, and about 45 words or fewer. The validator warns above 60.
- Everything must fit one phone screen without scrolling. `LESSONS=os.boot flutter test test/layout/os_test.dart` checks that.
- Ask first, explain afterwards. A question gets a card of its own.
- Six to ten cards make a lesson. If it needs more, split it.

### Blocks

| Type | Fields | Use |
|---|---|---|
| `text` | `md` | Reading |
| `callout` | `style`, `md`, `title`? | `note`, `key` (one big sentence), `misconception`, `depth` (the “hi” boxes) |
| `code` | `code`, `output`?, `highlight`?, `caption`? | `output: true` is drawn dark. `highlight` lists line numbers from 1 |
| `table` | `head`, `rows`, `caption`? | Two or three columns fit a phone |
| `compare` | `left`, `right`, `caption`? | Each side has `title` and `md`. For x86 against ARM |
| `layers` | `rows`, `caption`? | Rows with `label`, `note`?, `color`?. No colour makes a gap. Long notes go under the label |
| `bars` | `rows`, `log`?, `caption`? | Rows with `label`, `value`, `display`, `color`? |
| `question` | `ref` | A question by id, or write it in place under `question` |
| `sim` | `sim`, `config` | An interactive simulation, below. Say what to try in a `text` block above it |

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

| Name | Shows | Learner can |
|---|---|---|
| `story` | Anything you can script: messages between things on a map or a ladder | Choose between endings |
| `trace` | A program line by line, with stack, heap and output | Step |
| `threads` | Two or three threads, one instruction at a time | Choose who runs, try every ordering |
| `scheduler` | Who gets the CPU | Change nice values, add tasks |
| `tcp` | A sliding window with acknowledgements and losses | Lose packets, change the window |
| `congestion` | The congestion window over time | Lose packets, cause a timeout |
| `paging` | Address, TLB, page tables, page faults | Step |
| `cache` | Hits and misses, by address or over a matrix | Change ways or visiting order |
| `pipeline` | Five stages, stalls, forwarding, wrong guesses | Switch forwarding |
| `coherence` | MESI states of one cache line | Read and write from any core |
| `predictor` | One-bit and two-bit branch prediction | Switch between them |
| `bits` | Integers, addition, floats or IPv4 subnets as bits | Flip bits |
| `logic` | Gates and wires | Flip inputs |
| `speedup` | Amdahl's and Gustafson's laws | Move both sliders |

Keep animations small: a drawing over about 300 points high doesn't fit under a title and a sentence.

### `story`

The one to reach for first. Things sit on a grid, and each step says what moves and what changes.

```json
{
  "nodes": [
    { "id": "pc", "label": "Laptop", "icon": "laptop", "at": [0, 0], "text": "10.0.0.5" },
    { "id": "sw", "label": "Switch", "icon": "switch", "at": [1, 0], "color": "amber", "text": ["port 1: ?"] },
    { "id": "srv", "label": "Server", "icon": "server", "at": [2, 0], "color": "green" }
  ],
  "links": [["pc", "sw"], ["sw", "srv"]],
  "steps": [
    { "note": "The laptop sends a frame.",
      "move": [{ "from": "pc", "to": "sw", "label": "frame" }] },
    { "note": "The switch learns where the laptop is.",
      "set": { "sw": ["port 1: laptop"] }, "mark": ["sw"] },
    { "note": "What happens to the frame now?",
      "ask": [
        { "label": "It arrives", "steps": [{ "note": "Passed on.", "move": [{ "from": "sw", "to": "srv", "label": "frame" }] }] },
        { "label": "It is lost", "steps": [{ "note": "Nobody notices.", "move": [{ "from": "sw", "to": "srv", "label": "frame", "lost": true }] }] }
      ] }
  ]
}
```

- **Nodes:** `id`, `label`, `at` as `[column, row]` (the column may be a half such as `0.5`, the row is a whole number), `icon`?, `color`?, `text`? (a line, or a list of lines), `hidden`?. Up to three columns and three rows read well on a phone, four columns only with short labels.
- **Icons:** laptop, phone, server, router, switch, cloud, disk, chip, memory, person, lock, key, wifi, globe, mail, file, gear, clock, database, shield, box, queue, bell, attacker, code, table, tower.
- **Steps:** `note` is one short sentence (two lines on a phone, 90 letters, three at most). `move` is a list of messages that travel at once, each with `from`, `to`, `label`?, `color`?, `lost`?. `set` replaces a node's text, `mark` puts a border round nodes for this step, `show` and `hide` nodes, `link` and `unlink` pairs.
- **`ask`** must be in the last step of a list. Each choice has its own `steps`.
- **Labels** of sideways moves sit above the row, so keep them short (up to about 14 letters between neighbours).

With `"layout": "ladder"` the nodes are columns (two or three, no `at`) and time runs downwards, as in a handshake diagram. A move from a node to itself is a remark on its line. `rows` (default 6) is how many messages show at once; older ones scroll away.

### `trace`

```json
{
  "code": ["int* p = new int(5);", "*p = 6;", "delete p;"],
  "steps": [
    { "line": 1, "call": "main", "vars": { "p": "->h" }, "heap": { "h": "int 5" }, "note": "new returns an address." },
    { "line": 2, "heap": { "h": "int 6" } },
    { "line": 3, "free": ["h"], "note": "p still points there." }
  ]
}
```

- Each step gives only what changes: `line`, `call` (a function starts), `ret` (it returned), `vars` (in the running function, or `"main.x"` for another), `unset`, `heap`, `free` (crossed out), `drop` (gone), `out` (printed text), `note`.
- A value written `->name` is a pointer. It draws an arrow to a heap item or a variable, and says "dangling" if there is none.
- `left` and `right` rename the headings, for example to "Registers" and "Memory".
- Up to about 9 lines of code of 40 letters, and 6 variables.

### `tcp` and `congestion`

`tcp`: `packets` (to 12), `window`, `delay` (ticks one way, 2 to 8), `lose` (packets whose first copy is lost), `buffer` and `readEvery` (a receiver with little room, whose application reads one packet every so many ticks), `controls` from `lose`, `window`.

`congestion`: `start`, `ssthresh`, `capacity` (a window above it loses a packet), `controls` from `loss`, `timeout`. One step is one round trip.

### `paging`

```json
{ "addresses": ["0x7f5bec50f123"], "pages": { "0x7f5bec50f": "0x1a2b3" }, "faults": {}, "tlb": 2, "levels": 4 }
```

`pages` maps page numbers to frames. Pages in `faults` get their frame when first touched. `tlb` 0 leaves the TLB out.

### `cache`

`sets`, `ways`, `lineBytes` (powers of two), `addressBits`, and `accesses`: addresses, or `"w12"` for a write to 12. Or `matrix` with `rows`, `cols`, `elementBytes`, `order` (`rows` or `columns`). `controls` from `ways`, `order`.

### `pipeline`

`program`: up to 8 of `add sub mul and or xor addi lw sw beq bne nop` with registers `r1` and so on. Write `{ "code": "beq r1, r2, end", "mispredicted": true }` for a wrong guess: the two instructions after it are thrown away. `forwarding` (default true), `controls`: `forwarding`.

### `coherence`, `predictor`, `speedup`

- `coherence`: `cores` (2 or 3), `line` (variables sharing the cache line), `script` and `buttons` such as `"0r x"` and `"1w x"`.
- `predictor`: `pattern` such as `"TTTN TTTN"`, `bits` (1 or 2), `start`, `controls`: `bits`.
- `speedup`: `law` (`amdahl` or `gustafson`), `parallel` (percent), `cores`.

### `bits` and `logic`

- `bits` with `mode`: `integer` (`bits` 4, 8 or 16, `value`, `show` from `unsigned`, `signed`, `hex`), `add` (`value`, `other`), `float32` (`value`), `ipv4` (`address`, `prefix`).
- `logic`: `inputs`, `gates` with `id`, `op` (`not and or xor nand nor xnor mux dff buffer`), `in` and an optional `at`, `outputs` from a name to a gate, `on` (what starts as 1), `table` for a truth table. A `mux` takes a, b and the chooser. A `dff` takes D and the clock. Gates may feed back, so latches work.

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

Two optional lists keep a card simple:

- `show`: which parts to draw, from `states` (the three boxes), `history` (who had the CPU lately) and `shares` (percentages). Default: all.
- `controls`: what the learner can change, from `nice`, `timer` and `add`. Default: none, only play and step.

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
