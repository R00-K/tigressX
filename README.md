# Layered Tigress Virtualization

An iterative Tigress virtualization pipeline for C programs targeting
Windows x64 with MinGW-w64.

The pipeline discovers functions from the supplied C source and virtualizes
them one at a time. Each successful Tigress pass consumes the complete output
of the previous pass, so the final source contains accumulated virtualization
layers rather than independent transformations of the original file.

## What it does

For every discovered function, in source order:

1. Run Tigress `Virtualize` on the current source.
2. Apply the project-local Windows x64 pointer-width patch.
3. Compile the transformed source with MinGW-w64.
4. Use the successful output as the input to the next stage.

After the last function, the script compiles a final Windows PE, checks its
architecture, and runs it under Wine. Every run creates a new timestamped
directory under `build/`; previous build directories are not modified.

## Repository contents

| Path | Purpose |
| --- | --- |
| `build_and_test.sh` | Generic iterative build, virtualization, and runtime test script |
| `patch_pointer_width.py` | Fixes Tigress 32-bit pointer storage generated for MinGW-w64 x64 |
| `ccwrap/` | Project-local compiler wrapper used during Tigress parsing |
| `compat/` | Header shims that keep Tigress 4.2.0 away from unsupported GCC SIMD syntax |
| `client_single.c` | Original Windows client example |
| `test-inputs/` | Independent deterministic test programs |

## Prerequisites

The tested environment uses:

- Linux host
- Tigress 4.2.0 available as `tigress`
- MinGW-w64 x86-64 GCC available as `x86_64-w64-mingw32-gcc`
- Wine available as `wine`
- Python 3, Perl, GNU `file`, and MinGW `objdump`

The project-local `ccwrap/x86_64-w64-mingw32-gcc` wrapper must remain
executable.

## Usage

From the repository root:

```bash
chmod +x build_and_test.sh
MINGW_LIBS="" ./build_and_test.sh test-inputs/fifteen_functions.c
```

For the original client, retain Winsock linkage:

```bash
MINGW_LIBS="-lws2_32" ./build_and_test.sh client_single.c
```

The final PE and all intermediate sources/logs are written to a directory
such as:

```text
build/20261227_124529/
├── fn_1_initialize_network/
├── fn_2_connect_server/
├── ...
├── fifteen_functions_vz_final.c
└── fifteen_functions_vz.exe
```

## Optional configuration

`build_and_test.sh` supports these environment variables:

- `MINGW_LIBS`: space-separated linker libraries. It defaults to
  `-lws2_32` for compatibility with the original client; set it to an empty
  string for programs with no Winsock dependency.
- `MINGW_OPT`: compiler options; defaults to `-O0`.
- `EXPECTED_MARKERS`: pipe-separated strings required in Wine output, for
  example `EXPECTED_MARKERS="ready|completed"`.
- `WINE_ENV`: Wine environment assignment, for example
  `WINE_ENV="WINEDEBUG=-all"`.

The generic runtime check requires only a zero Wine exit status unless
`EXPECTED_MARKERS` is supplied.

## Why the compatibility files exist

Tigress 4.2.0 cannot parse some GCC 13 MinGW SIMD intrinsic headers pulled in
through `windows.h`. The compiler wrapper prepends `compat/` only while
Tigress performs its parsing pass. The final MinGW compilation uses the real
system headers, not the compatibility shims.

Tigress 4.2.0 can also emit 32-bit `unsigned long` pointer storage for a
Windows x64 target. `patch_pointer_width.py` changes the affected generated
pointer stores/read-backs to 64-bit-safe forms before compilation.

## Verifying layering

Do not infer layering from the number of output files alone. Check that:

- Each later raw source contains VM symbols for all earlier successful
  functions.
- Stage source hashes differ and grow as functions are added.
- The final source matches the last successful patched stage.
- The final PE contains Tigress VM structures and runs with the expected
  output.

## Limitations

- Function discovery targets normal GCC/MinGW C function definitions. Highly
  unusual macro-generated or nonstandard syntax may require an explicit
  discovery enhancement.
- The target configuration is Windows x64 through MinGW-w64 and Wine; native
  Windows behavior is not independently guaranteed.
- The pipeline virtualizes functions sequentially, which increases build time,
  generated source size, and the chance that a later function exposes a
  compiler or Tigress limitation.

## License

No license is declared yet. Add a license before publishing the repository if
you want others to reuse, modify, or redistribute it under explicit terms.
