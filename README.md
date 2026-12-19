# valvalia-llama

A greedy `llama2.c` v0 checkpoint inference runtime in valvalia.

## Parity

Native valvalia and `llama2.c` `-O3` gave the same printed output byte for byte on `stories260K` and `stories15M` with `"Once upon a time"`, temperature 0, and 128 requested steps. The valvalia interpreter matched on `stories260K`. Runs can stop early. Claims cover stdout only.

## Units

Four units live in `llama/`.

- `math`
- `tokenizer` (BPE with byte fallback)
- `transformer` (KV cache, RoPE, grouped-query attention, SwiGLU)
- `app`

The `math`, `tokenizer`, and `transformer` units have empty authority ceilings. The `app` unit gets arguments, read access to the model directory, a clock, stdout, and stderr.

## Requirements

Run the commands below from a Linux x86-64 shell with Git, Bash, gzip, GNU command line tools, jq, curl, `cc` with `libm`, awk, and `lscpu`.

## Setup and test

```sh
git clone https://github.com/lkjsxc/valvalia-llama
cd valvalia-llama
sh scripts/setup.sh
bash scripts/test.sh
```

`scripts/setup.sh` clones [lkjsxc/valvalia](https://github.com/lkjsxc/valvalia) at `ede191cd351dd90ffb55cea233cfe5aa037718a2`, pinned in `valvalia.rev`, and bootstraps it.

`scripts/test.sh` uses only a synthetic fixture after setup. It runs three prompts on native unit and whole builds and two prompts on the interpreter. It tests reuse after a `math` edit and rejection of an environment read in `transformer`.

## Reproduction

The default 32K tokenizer for `stories15M` comes from Llama 2 under [Meta's terms](https://ai.meta.com/llama/license/). Scripts fetch these third-party inputs separately. None are redistributed here.

```sh
bash scripts/reproduce.sh
```

`scripts/reproduce.sh` checks SHA-256 pins on downloads, compares native stdout with `llama2.c` `-O3` on both models, and benchmarks `stories15M`. It prints the path to `report.txt`.

Alternative commands cover smaller or broader checks.

- `bash scripts/reproduce.sh --260k-only` runs native `stories260K` parity alone.
- `bash scripts/reproduce.sh --interpreter` adds slow interpreter parity on `stories260K` to the full run.

## Context benchmark

These previous single-thread `stories15M` generation rates are included for context only. Results are machine dependent. Medians come from five interleaved rounds with 256 requested steps on a shared AMD Ryzen 9 9955HX with GCC 13.3.0. Values report generation tokens/s after the first token.

| Build | Generation tokens/s |
| --- | --- |
| valvalia native | 34.0 |
| `llama2.c` `-O2` | 155.9 |
| `llama2.c` `-O3` | 171.5 |
| `llama2.c` `-O3 -march=native` | 167.7 |

## Contributions

The repository does not take outside issues or pull requests. Reading, forking and reuse under Apache-2.0 are welcome.

## License and credits

Licensed under Apache-2.0 (`LICENSE`, `NOTICE`).

Credits include the MIT C reference [karpathy/llama2.c](https://github.com/karpathy/llama2.c) at `350e04fe35433e6d2941dce5a1f53308f87058eb` and the MIT TinyLlamas checkpoints from [karpathy/tinyllamas](https://huggingface.co/karpathy/tinyllamas), also the source of `tok512.bin`. The default 32K tokenizer for `stories15M` comes from Llama 2 under [Meta's terms](https://ai.meta.com/llama/license/). Scripts fetch these third-party inputs separately. None are redistributed here.
