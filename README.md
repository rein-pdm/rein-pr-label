# pr-label

A [Rein](https://github.com/rein-lang/rein) program. It gives a pull request one kind label. `pr-handling` runs it before any other work on a pull request.

## Install

```sh
rein install -g "pr-label@git+https://github.com/tupe12334/rein-pr-label.git#v0.2.0"
```

## Labels

The title gives the kind. A judgment is asked only when the title names none.

| Label | Title type |
| --- | --- |
| `bug` | `fix`, `bugfix`, `hotfix` |
| `enhancement` | `feat`, `feature`, `perf` |
| `documentation` | `docs`, `doc` |
| `maintenance` | `refactor`, `test`, `ci`, `build`, `chore`, `style`, `revert`, `deps` |

- A pull request that already has one of these labels, or `dependencies`, stays as it is. Other labels, such as `wip`, do not count.
- A missing label is created only in a repository that the `gh` login administers. Elsewhere the pull request is skipped.
- A closed pull request, or a repository where the login may not label, is skipped.

## Answer

One word: `labelled`, `skipped` or `failed`. The script prints the reason of a skip on stderr, and the cause and a run code of a failure. A caller goes on after `failed`, because a label never blocks.

## Use

```ts
import { main as pr_label } from "pr-label";

const label: "labelled" | "skipped" | "failed" = await pr_label(pr=pr);
```

`scripts/label-pr.sh <pr> check` changes nothing. It prints `missing` when a run has work to do, so a caller can skip the program on a labelled pull request.

## Test

```sh
bash scripts/test.sh
```

## License

[PolyForm Shield 1.0.0](LICENSE).
