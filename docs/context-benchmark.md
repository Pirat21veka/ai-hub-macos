# Benchmark: how much context does the AI receive?

**English** | [Русский](context-benchmark.ru.md)

A reproducible `ProjectContextBuilder` check on a synthetic project with 7 sections and 16 documents.

## Results

| Metric | Value |
|---|---:|
| Sections in the project | 7 |
| Documents in the project | 16 |
| Documents on the selected route | 4 |
| Task context estimate | ≈ 12,105 tokens |
| Full project text estimate | ≈ 46,575 tokens |
| Context share | 26.0% |
| Estimated reduction | 74.0% |

Route: `project passport → Analytics → Reports → Export → documents of that branch`. Passports and documents from four sibling branches are not included.

## What this means

The project passport sets rules and a map, path passports add constraints and criteria, and the selected branch’s documents provide the facts. The AI does not receive the whole disk and does not mix in neighbouring sections.

## Reproduce

```bash
swift test --filter PilotBenchmarkTests
```

The test prints:

```text
PILOT_BENCHMARK context_tokens=12105 full_tokens=46575 share_percent=26.0 savings_percent=74.0 documents_in_route=4 total_sections=7
```

Test source: `Tests/AIHubCoreTests/PilotBenchmarkTests.swift`. Algorithm: `Sources/AIHubCore/ProjectContextBuilder.swift`.

## Limitations

- the token estimate is a heuristic: `ceil(character count / 3.2)`, not billing and not a model-specific tokenizer;
- the project is synthetic and exists to check routing; it is not a real customer case;
- this test does not measure answer quality — less context does not always mean a better answer;
- before promising commercial savings, repeat the measurement on pilot documents and add actual provider usage.
