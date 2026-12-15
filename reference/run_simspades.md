# Run one SpaDES stage and return its output manifest

The worker behind
[`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md).
Runs
[`SpaDES.core::simInitAndSpades()`](https://spades-core.predictiveecology.org/reference/simInitAndSpades.html)
under the safe options
([`with_spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/with_spades_safe_options.md)),
in this process or in an R subprocess (`launcher`), with this stage's
saved outputs (and figures) directed to `out_dir`, then returns the
manifest of files it wrote via
[`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md)
(plus any `plain` in-memory objects). The `simList` itself is never
returned or serialized. During the run, GDAL's write time in GeoPackages
is fixed, as in
[`write_spatial()`](https://github.com/FOR-CAST/SpaDES.targets/reference/write_spatial.md),
so a re-run on the same data writes the same files, terra's memory limit
and GDAL's block cache are capped (`mem_workers`, `gdal_cache_mb`), and
terra writes its temporary files to the run's scratch subdirectory
(`paths$scratchPath`). These settings are process-wide, so the values
they had are put back when the run ends, whether it succeeds or fails: a
crew worker does not carry one stage's settings into the next stage it
runs.

## Usage

``` r
run_simspades(
  modules,
  objects = list(),
  inputs = NULL,
  outputs = NULL,
  loadOrder = NULL,
  params = list(),
  times = list(start = 0, end = 1),
  paths = NULL,
  plain = character(),
  out_dir = ".",
  clean_out_dir = TRUE,
  seed = NULL,
  log_file = NULL,
  scratch_retain_days = 7,
  mem_workers = NULL,
  mem_frac = 0.5,
  gdal_cache_mb = getOption("SpaDES.targets.gdal_cache_mb", 512),
  fingerprint = NULL,
  .options = list(),
  setup = NULL,
  launcher = c("in_process", "callr"),
  renv_profile = NULL
)
```

## Arguments

- modules:

  Character vector (or list) of module names.

- objects:

  Named `list` of in-memory objects passed to
  `simInitAndSpades(objects =)` (small upstream components passed
  directly). Packed terra objects in it, such as an upstream stage's
  `plain` objects, are unpacked first with
  [`unpack_terra()`](https://github.com/FOR-CAST/SpaDES.targets/reference/pack_terra.md).

- inputs:

  A `data.frame` passed to `simInitAndSpades(inputs =)` so SpaDES loads
  file-backed upstream outputs itself; typically built with
  [`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)
  from an upstream manifest. `NULL` for none.

- outputs:

  A `data.frame` passed to `simInitAndSpades(outputs =)` declaring which
  objects to save and when (the mechanism a pipeline uses for
  per-timestep saves). `NULL` to rely solely on module-side saving
  (`registerOutputs()` / `Plots()`).

- loadOrder:

  Optional character vector passed to `simInitAndSpades(loadOrder =)` to
  set an explicit module load (and init) order. `NULL` (default) lets
  `SpaDES.core` infer it from module dependencies; set it when inference
  is ambiguous or broken (e.g. a stage whose modules carry `loadOrder`
  metadata referencing modules absent from the stage).

- params:

  A `list` of module parameters. Every module whose `.useCache` is not
  set gets `.useCache = FALSE`, so caching stays off as
  [`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md)
  intend: a module default that names events (e.g.
  `c(".inputObjects", "init")`) makes `simInit()` fail on SpaDES.core
  \>= 3.2.1.9040 with caching switched off
  (PredictiveEcology/SpaDES.core#506). A value the caller set is kept.

- times:

  A `list` with `start` and `end`.

- paths:

  A `list` of SpaDES paths (e.g. `modulePath`, `inputPath`,
  `scratchPath`). `outputPath` is overridden to `out_dir`. When
  `scratchPath` is set, the run uses a unique subdir beneath it so
  concurrent runs do not collide; see `scratch_retain_days` for how that
  scratch is reclaimed.

- plain:

  Character vector naming in-memory objects to also return, with terra
  objects packed by
  [`pack_terra()`](https://github.com/FOR-CAST/SpaDES.targets/reference/pack_terra.md);
  see
  [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md).

- out_dir:

  Directory for this stage's saved outputs and figures (set as
  `paths$outputPath`).

- clean_out_dir:

  Logical; when `TRUE` (default) the contents of `out_dir` are removed
  before the run so a re-run regenerates cleanly (terra's
  `writeRaster()`/`writeVector()` and module-side saves do not
  overwrite). Set `FALSE` for a post-processing stage whose `out_dir` is
  the shared per-study-area PARENT that holds the per-replicate
  sub-directories it reads (e.g. the `mode = "multi"` NRV / burn
  summaries, which aggregate across `out_dir/rep%02d/`): wiping it would
  delete the very rep outputs the stage consumes. Such stages must
  instead overwrite their own outputs in place.

- seed:

  Optional integer seed set before the run (for deterministic
  replicates).

- log_file:

  Optional path to a per-run SpaDES log. When set, the run uses a scalar
  `debug = 1` (which emits the per-event trace + informational output as
  messages) and every message is captured to `log_file`; a scalar
  `debug` deliberately avoids the debug-as-list crashes in current
  SpaDES.core (PredictiveEcology/SpaDES.core#322 and an unguarded
  `ifelse(debug < 1, ...)` in the event loop). Because base
  [`warnings()`](https://rdrr.io/r/base/warnings.html)/[`traceback()`](https://rdrr.io/r/base/traceback.html)
  miss `rlang`/`cli` conditions and depend on `options(warn)`, every
  warning is also captured as it is signalled to a sibling
  `*_warnings.txt`, and an `rlang` backtrace at the error site to a
  sibling `*_traceback.txt`. Stale logs from a prior run of the stage
  are removed first (the log dir lives outside the cleaned `out_dir`).
  `NULL` (default) disables per-run logging.

- scratch_retain_days:

  Numeric. A successful run removes its `scratchPath` subdir
  immediately; an R-level failure keeps it (renamed `*.FAILED`) for
  inspection. Before each run, leftover subdirs from earlier failed or
  killed runs are swept once older than this many days (default 7), so
  transient scratch never becomes long-term storage. `Inf` disables the
  sweep.

- mem_workers:

  Integer or `NULL`. Number of crew workers sharing this node's memory,
  or under a scheduler such as SLURM, sharing one job's memory limit.
  When set, terra's per-process memory is capped at
  `mem_max = mem_frac * (this node's RAM, or the job's limit) / mem_workers`
  GB so that concurrent workers do not collectively OOM the node or the
  job (terra's default `memfrac` is a per-process fraction of RAM with
  no cross-worker coordination). The cap only ever lowers terra's
  `memmax`: a lower limit already in place, such as terra's own default
  (16 GB in terra 1.9-50), is kept. `NULL` (default) leaves terra at its
  defaults.

- mem_frac:

  Numeric in (0, 1\]; the fraction of the node's RAM (or the job's
  limit) that all its workers' terra memory may collectively use
  (default 0.5, leaving headroom for the OS, non-terra R memory, and
  co-tenant processes). Only used when `mem_workers` is set.

- gdal_cache_mb:

  Size, in MB, to which GDAL's block cache
  ([`terra::gdalCache()`](https://rspatial.github.io/terra/reference/gdal.html))
  is lowered for the run; a smaller cache already set is kept. GDAL's
  default is 5% of RAM in each process (25-50 GB on a large node), and
  cropping a GeoTIFF stored one full row per block keeps every row the
  crop reads in that cache: in one pipeline, a crop of the Canada-wide
  SCANFI land cover to one study area read 16 GB of rows into it. The
  cache only holds copies of blocks read from files, so its size changes
  memory use and speed, not results. Defaults to
  `getOption("SpaDES.targets.gdal_cache_mb", 512)`, read when the stage
  runs, in the process that runs it: set the option where crew workers
  read it, such as the project's `.Rprofile`. `Inf` or `NULL` leaves the
  cache as it is.

- fingerprint:

  Not used by the run.
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  places the stage's
  [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md)
  here so that `targets`, which hashes the command, re-runs the stage
  when its module code or companion packages change.

- .options:

  Extra options merged over
  [`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md).
  The package each name belongs to is loaded before they are set, so a
  package that reads its own option while loading does not see the value
  given here (see
  [`with_spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/with_spades_safe_options.md)).

- setup:

  A function, or `NULL`, called with no arguments in the process that
  runs the simulation, after the safe options are set and before the
  seed and `simInit()`. For session state that cannot be passed as an
  object, such as logging in to a web service the modules download from.
  With `launcher = "callr"` it is serialized to the subprocess: call
  package functions with `::`, and do not rely on objects in the global
  environment.

- launcher:

  Where the simulation runs: `"in_process"` (default), or `"callr"`, a
  new R process started with
  [`callr::r()`](https://callr.r-lib.org/reference/r.html). Use
  `"callr"` when the simulation's packages must not load into this
  process, for example when they are installed only in a separate renv
  profile. The arguments go to the subprocess through a file and only
  the manifest comes back. A `SpatRaster` in `objects` whose values are
  in a file crosses as a reference to that file, so the subprocess reads
  it from disk as this process would.

- renv_profile:

  With `launcher = "callr"`, the renv profile the subprocess activates
  before it loads anything: it sets `RENV_PROFILE` and sources
  `renv/activate.R` from the working directory. SpaDES.targets must be
  installed in that profile's library. `NULL` (default) leaves the
  subprocess on this process's library paths.

## Value

The
[`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md)
result: a `list` with a `manifest` `data.frame`, a `files` character
vector, and any `plain` objects.
