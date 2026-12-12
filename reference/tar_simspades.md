# Target factory: a SpaDES stage as `targets`

Builds the `targets` for one `simInitAndSpades` stage:

## Usage

``` r
tar_simspades(
  name,
  modules,
  objects = quote(list()),
  inputs = NULL,
  outputs = NULL,
  loadOrder = NULL,
  params = list(),
  times = list(start = 0, end = 1),
  paths = NULL,
  plain = character(),
  out_dir = NULL,
  clean_out_dir = TRUE,
  seed = NULL,
  log_file = NULL,
  format = "rds",
  pattern = NULL,
  iteration = NULL,
  mem_workers = getOption("SpaDES.targets.mem_workers", NULL),
  mem_frac = getOption("SpaDES.targets.mem_frac", 0.5),
  gdal_cache_mb = NULL,
  fingerprint = getOption("SpaDES.targets.fingerprint", FALSE),
  fingerprint_modules = NULL,
  .options = list(),
  setup = NULL,
  launcher = c("in_process", "callr"),
  renv_profile = NULL,
  ...
)
```

## Arguments

- name:

  Character scalar; the primary target's name.

- modules:

  Character vector (or list) of module names for this stage.

- objects:

  A **quoted** expression giving the small in-memory upstream components
  to pass as `simInitAndSpades(objects =)` (e.g.
  `quote(list(sppEquiv = preamble$sppEquiv))`). Defaults to
  `quote(list())`.

- inputs:

  A **quoted** expression giving the `simInit(inputs=)` table of
  file-backed upstream outputs, typically
  `quote(sim_inputs(preamble, objects = c(...), files = preamble_files))`.
  `NULL` for none.

- outputs:

  A **quoted** expression (or literal `data.frame`) declaring which
  objects to save and when, passed to `simInit(outputs=)`. `NULL` to
  rely solely on module-side saving (`registerOutputs()` / `Plots()`).

- loadOrder, params, times, paths, seed, .options:

  Passed through to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md).
  Set `loadOrder` (a character vector of module names) when a stage's
  automatic load-order inference is ambiguous or broken.

- plain:

  Character vector naming in-memory objects the primary target should
  also return. Terra objects in them are packed with
  [`pack_terra()`](https://github.com/FOR-CAST/SpaDES.targets/reference/pack_terra.md):
  downstream stages get them unpacked through `objects`, but
  [`targets::tar_read()`](https://docs.ropensci.org/targets/reference/tar_read.html)
  returns them packed (see
  [`unpack_terra()`](https://github.com/FOR-CAST/SpaDES.targets/reference/pack_terra.md)).

- out_dir:

  Directory for this stage's saved outputs and figures; defaults to
  `file.path("outputs", name)`.

- clean_out_dir:

  Logical passed to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md);
  when `TRUE` (default) `out_dir` is wiped before the run. Set `FALSE`
  for a post-processing stage whose `out_dir` is the shared parent
  holding the per-replicate sub-directories it reads (e.g.
  `mode = "multi"` summaries).

- log_file:

  Passed to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md):
  path to a per-run SpaDES debug log (plus sibling `*_warnings.txt` /
  `*_traceback.txt`). Pass a **quoted** expression when it references
  the branch variable, e.g.
  `log_file = quote(file.path("outputs", "logs", sprintf("mainSim_rep%02d.log", rep_index)))`.
  `NULL` (default) disables per-run logging.

- format:

  `targets` storage format for the primary target (default `"rds"`; use
  `"qs2"` if the `qs2` format is registered).

- pattern:

  A **quoted** `targets` dynamic-branching pattern (e.g.
  `quote(map(rep_index))`) to run this stage as one branch per element,
  each writing to its own `out_dir`/`seed`. Pass `out_dir`/`seed` as
  **quoted** expressions referencing the branch variable, e.g.
  `out_dir = quote(file.path("outputs", "mainSim", sprintf("rep%02d", rep_index)))`
  and `seed = quote(rep_index)`. The companion `name_files` target
  branches in lockstep (mapping over the primary, so each branch tracks
  its own files). `NULL` (default) emits a single unbranched pair,
  byte-identical to before.

- iteration:

  Iteration method for the **branched** primary target; only used when
  `pattern` is non-`NULL`. Defaults to `"list"` because
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  returns a list per branch (the `targets` default `"vector"` would try
  to combine those per-branch lists).

- mem_workers, mem_frac:

  Passed to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  to cap terra's per-process memory so concurrent workers on a node do
  not collectively OOM it. `mem_workers` (the number of workers sharing
  a node) defaults to `getOption("SpaDES.targets.mem_workers")` so a
  pipeline can set it once for every stage; `NULL` leaves terra at its
  defaults. Resolved at pipeline definition time and baked into each
  stage's command.

- gdal_cache_mb:

  Passed to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md):
  the size in MB to which GDAL's block cache is lowered for the run.
  `NULL` (default) leaves it out of the command, so
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  reads `getOption("SpaDES.targets.gdal_cache_mb", 512)` when the stage
  runs, and changing the option re-runs nothing. A value given here is
  baked into the stage's command.

- fingerprint:

  Whether to make the stage re-run when its code changes. `FALSE`
  (default, via `getOption("SpaDES.targets.fingerprint", FALSE)`) leaves
  the command exactly as before: it names its modules only as strings,
  so editing a module or upgrading a package it uses does **not**
  invalidate the stage. `TRUE` splices
  [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md)
  of `modules` into the command (reading modules from
  `paths$modulePath`, default `"modules"`, and packages per
  `getOption("SpaDES.targets.fingerprint_packages", "remote")`), so that
  `targets` sees any change to that code. A character vector is spliced
  as given. A quoted expression, e.g. `quote(stage_code)` naming another
  target, is spliced as code, so the stage depends on that target: use
  it with `renv_profile`, where `TRUE` would read package versions from
  the wrong library and is an error. Opt-in because turning it on
  changes every stage's command once, which invalidates all existing
  stages on the next run.

- fingerprint_modules:

  Character vector of further modules whose code the stage depends on
  without running them itself: modules that one of `modules` runs nested
  inside it, from the same `paths$modulePath` (for example a
  data-preparation module that runs `Biomass_core` internally). With
  `fingerprint = TRUE` they are added to the stage's fingerprint,
  packages in their `reqdPkgs` included, so a change to their code
  re-runs the stage. They are not passed to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md).
  Each must be found in `paths$modulePath`, or defining the pipeline
  stops (see
  [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md)'s
  `extra_modules`). Ignored when `fingerprint` is `FALSE`; an error
  beside a supplied `fingerprint` vector. `NULL` (default) leaves the
  command exactly as before.

- setup:

  A **quoted** expression giving the function
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  calls before `simInit()` (see there), e.g. `quote(drive_login)`, so
  the stage depends on it. `NULL` (default) for none.

- launcher, renv_profile:

  Passed to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md):
  `launcher = "callr"` runs the stage in an R subprocess, and
  `renv_profile` names the renv profile that subprocess activates. Then
  only the target command needs SpaDES.targets in the pipeline's own
  library; SpaDES.core and the modules' packages need only be in the
  profile.

- ...:

  Further arguments to
  [`targets::tar_target_raw()`](https://docs.ropensci.org/targets/reference/tar_target.html)
  for the primary target, such as `resources`, `deployment` or `cue`.

## Value

A `list` of two `tar_target` objects (the primary, then the companion
`format = "file"` target) — return it from `_targets.R` like any target
list.

## Details

- a **primary** target `name` that runs the stage
  ([`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md))
  and returns its output `manifest` (a `data.frame` mapping each saved
  `objectName` to its `file`), the `files` character vector, and any
  `plain` in-memory objects; and

- one **`format = "file"`** target `name_files` whose command is
  `name[["files"]]`, so `targets` content-hashes every file the stage
  wrote (per-timestep saves, summary dumps, and `Plots()` figures alike)
  and invalidates downstream when any of them change.

Downstream stages consume the plain components as `name$<obj>` and the
saved files via
[`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)
on `name$manifest` (passing `name_files` as the `files` dependency),
feeding them to their own `simInit` through `inputs`. No `simList` ever
crosses a target boundary.

`setup`, `launcher`, `renv_profile` and `gdal_cache_mb` enter the
command only when set, so a stage that leaves them at their defaults
keeps the same command.

## See also

[`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md),
[`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md),
[`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)

## Examples

``` r
tl <- tar_simspades("preamble", modules = "LandWeb_preamble")
length(tl) # primary + companion file target
#> [1] 2
```
