#' Run one SpaDES stage and return its output manifest
#'
#' The worker behind [tar_simspades()]. Runs `SpaDES.core::simInitAndSpades()`
#' under the safe options ([with_spades_safe_options()]), in this process or in
#' an R subprocess (`launcher`), with this stage's saved outputs (and figures)
#' directed to `out_dir`, then returns the manifest of files it wrote via
#' [extract_outputs()] (plus any `plain` in-memory objects). The `simList`
#' itself is never returned or serialized. During the run, GDAL's write time in
#' GeoPackages is fixed, as in [write_spatial()], so a re-run on the same data
#' writes the same files, terra's memory limit and GDAL's block cache are capped
#' (`mem_workers`, `gdal_cache_mb`), and terra writes its temporary files to the
#' run's scratch subdirectory (`paths$scratchPath`). These settings are
#' process-wide, so the values they had are put back when the run ends, whether
#' it succeeds or fails: a crew worker does not carry one stage's settings into
#' the next stage it runs.
#'
#' @param modules Character vector (or list) of module names.
#' @param objects Named `list` of in-memory objects passed to
#'   `simInitAndSpades(objects =)` (small upstream components passed directly).
#'   Packed terra objects in it, such as an upstream stage's `plain` objects,
#'   are unpacked first with [unpack_terra()].
#' @param inputs A `data.frame` passed to `simInitAndSpades(inputs =)` so SpaDES
#'   loads file-backed upstream outputs itself; typically built with
#'   [sim_inputs()] from an upstream manifest. `NULL` for none.
#' @param outputs A `data.frame` passed to `simInitAndSpades(outputs =)`
#'   declaring which objects to save and when (the mechanism a pipeline uses
#'   for per-timestep saves). `NULL` to rely solely on module-side saving
#'   (`registerOutputs()` / `Plots()`).
#' @param loadOrder Optional character vector passed to
#'   `simInitAndSpades(loadOrder =)` to set an explicit module load (and init)
#'   order. `NULL` (default) lets `SpaDES.core` infer it from module
#'   dependencies; set it when inference is ambiguous or broken (e.g. a stage
#'   whose modules carry `loadOrder` metadata referencing modules absent from
#'   the stage).
#' @param params A `list` of module parameters. Every module whose `.useCache` is not set
#'   gets `.useCache = FALSE`, so caching stays off as [spades_safe_options()] intend: a
#'   module default that names events (e.g. `c(".inputObjects", "init")`) makes `simInit()`
#'   fail on SpaDES.core >= 3.2.1.9040 with caching switched off
#'   (PredictiveEcology/SpaDES.core#506). A value the caller set is kept.
#' @param times A `list` with `start` and `end`.
#' @param paths A `list` of SpaDES paths (e.g. `modulePath`, `inputPath`,
#'   `scratchPath`). `outputPath` is overridden to `out_dir`. When `scratchPath`
#'   is set, the run uses a unique subdir beneath it so concurrent runs do not
#'   collide; see `scratch_retain_days` for how that scratch is reclaimed.
#' @param plain Character vector naming in-memory objects to also return, with
#'   terra objects packed by [pack_terra()]; see [extract_outputs()].
#' @param out_dir Directory for this stage's saved outputs and figures
#'   (set as `paths$outputPath`).
#' @param clean_out_dir Logical; when `TRUE` (default) the contents of `out_dir`
#'   are removed before the run so a re-run regenerates cleanly (terra's
#'   `writeRaster()`/`writeVector()` and module-side saves do not overwrite).
#'   Set `FALSE` for a post-processing stage whose `out_dir` is the shared
#'   per-study-area PARENT that holds the per-replicate sub-directories it reads
#'   (e.g. the `mode = "multi"` NRV / burn summaries, which aggregate across
#'   `out_dir/rep%02d/`): wiping it would delete the very rep outputs the stage
#'   consumes. Such stages must instead overwrite their own outputs in place.
#' @param seed Optional integer seed set before the run (for deterministic
#'   replicates).
#' @param log_file Optional path to a per-run SpaDES log. When set, the run uses a
#'   scalar `debug = 1` (which emits the per-event trace + informational output as
#'   messages) and every message is captured to `log_file`; a scalar `debug`
#'   deliberately avoids the debug-as-list crashes in current SpaDES.core
#'   (PredictiveEcology/SpaDES.core#322 and an unguarded `ifelse(debug < 1, ...)`
#'   in the event loop). Because base `warnings()`/`traceback()` miss `rlang`/`cli`
#'   conditions and depend on `options(warn)`, every warning is also captured as it
#'   is signalled to a sibling `*_warnings.txt`, and an `rlang` backtrace at the
#'   error site to a sibling `*_traceback.txt`. Stale logs from a prior run of the
#'   stage are removed first (the log dir lives outside the cleaned `out_dir`).
#'   `NULL` (default) disables per-run logging.
#' @param scratch_retain_days Numeric. A successful run removes its `scratchPath`
#'   subdir immediately; an R-level failure keeps it (renamed `*.FAILED`) for
#'   inspection. Before each run, leftover subdirs from earlier failed or killed
#'   runs are swept once older than this many days (default 7), so transient
#'   scratch never becomes long-term storage. `Inf` disables the sweep.
#' @param mem_workers Integer or `NULL`. Number of crew workers sharing this node's
#'   memory, or under a scheduler such as SLURM, sharing one job's memory limit.
#'   When set, terra's per-process memory is capped at `mem_max = mem_frac * (this
#'   node's RAM, or the job's limit) / mem_workers` GB so that concurrent workers do
#'   not collectively OOM the node or the job (terra's default `memfrac` is a
#'   per-process fraction of RAM with no cross-worker coordination). The cap only
#'   ever lowers terra's `memmax`: a lower limit already in place, such as terra's
#'   own default (16 GB in terra 1.9-50), is kept. `NULL` (default) leaves terra at
#'   its defaults.
#' @param mem_frac Numeric in (0, 1]; the fraction of the node's RAM (or the job's
#'   limit) that all its workers' terra memory may collectively use (default 0.5,
#'   leaving headroom for the OS, non-terra R memory, and co-tenant processes). Only
#'   used when `mem_workers` is set.
#' @param gdal_cache_mb Size, in MB, to which GDAL's block cache
#'   ([terra::gdalCache()]) is lowered for the run; a smaller cache already set is
#'   kept. GDAL's default is 5% of RAM in each process (25-50 GB on a large node),
#'   and cropping a GeoTIFF stored one full row per block keeps every row the crop
#'   reads in that cache: in one pipeline, a crop of the Canada-wide SCANFI land cover to
#'   one study area read 16 GB of rows into it. The cache only holds copies of
#'   blocks read from files, so its size changes memory use and speed, not
#'   results. Defaults to `getOption("SpaDES.targets.gdal_cache_mb", 512)`, read
#'   when the stage runs, in the process that runs it: set the option where crew
#'   workers read it, such as the project's `.Rprofile`. `Inf` or `NULL` leaves the
#'   cache as it is.
#' @param fingerprint Not used by the run. [tar_simspades()] places the stage's
#'   [stage_fingerprint()] here so that `targets`, which hashes the command, re-runs
#'   the stage when its module code or companion packages change.
#' @param .options Extra options merged over [spades_safe_options()]. The
#'   package each name belongs to is loaded before they are set, so a package
#'   that reads its own option while loading does not see the value given here
#'   (see [with_spades_safe_options()]).
#' @param setup A function, or `NULL`, called with no arguments in the process
#'   that runs the simulation, after the safe options are set and before the
#'   seed and `simInit()`. For session state that cannot be passed as an object,
#'   such as logging in to a web service the modules download from. With
#'   `launcher = "callr"` it is serialized to the subprocess: call package
#'   functions with `::`, and do not rely on objects in the global environment.
#' @param launcher Where the simulation runs: `"in_process"` (default), or
#'   `"callr"`, a new R process started with [callr::r()]. Use `"callr"` when the
#'   simulation's packages must not load into this process, for example when
#'   they are installed only in a separate renv profile. The arguments go to the
#'   subprocess through a file and only the manifest comes back. A `SpatRaster`
#'   in `objects` whose values are in a file crosses as a reference to that
#'   file, so the subprocess reads it from disk as this process would.
#' @param renv_profile With `launcher = "callr"`, the renv profile the
#'   subprocess activates before it loads anything: it sets `RENV_PROFILE` and
#'   sources `renv/activate.R` from the working directory. SpaDES.targets must
#'   be installed in that profile's library. `NULL` (default) leaves the
#'   subprocess on this process's library paths.
#' @return The [extract_outputs()] result: a `list` with a `manifest`
#'   `data.frame`, a `files` character vector, and any `plain` objects.
#' @export
run_simspades <- function(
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
) {
  launcher <- match.arg(launcher)
  if (!is.null(setup) && !is.function(setup)) {
    stop("`setup` must be a function or NULL.", call. = FALSE)
  }
  check_gdal_cache_mb(gdal_cache_mb)
  if (identical(launcher, "callr")) {
    ## every argument but these three, which do not apply to the run itself
    args <- list(
      modules = modules,
      objects = pack_for_subprocess(objects),
      inputs = inputs,
      outputs = outputs,
      loadOrder = loadOrder,
      params = params,
      times = times,
      paths = paths,
      plain = plain,
      out_dir = out_dir,
      clean_out_dir = clean_out_dir,
      seed = seed,
      log_file = log_file,
      scratch_retain_days = scratch_retain_days,
      mem_workers = mem_workers,
      mem_frac = mem_frac,
      ## the value resolved here, from this process's option if not given
      gdal_cache_mb = gdal_cache_mb,
      .options = .options,
      setup = setup
    )
    return(run_in_subprocess(args, renv_profile = renv_profile))
  }
  if (!is.null(renv_profile)) {
    stop("`renv_profile` needs `launcher = \"callr\"`.", call. = FALSE)
  }
  rlang::check_installed("SpaDES.core")
  ## This stage's saved outputs and figures land in its own directory, which the
  ## companion `format = "file"` target hashes. Clear it first so a re-run (after
  ## a failure, or a `targets` invalidation) regenerates cleanly: terra's
  ## `writeRaster()`/`writeVector()` and module-side saves do NOT overwrite, so
  ## leftover files from a prior run would error. Guard against clobbering `.`.
  ## `clean_out_dir = FALSE` skips this: a post-processing stage sets `out_dir`
  ## to the shared per-study-area PARENT that HOLDS its per-rep input sub-dirs
  ## (`out_dir/rep%02d/`), so wiping would delete the reps it must read.
  if (
    isTRUE(clean_out_dir) &&
      !identical(fs::path_abs(out_dir), fs::path_abs(".")) &&
      fs::dir_exists(out_dir)
  ) {
    unlink(list.files(out_dir, full.names = TRUE), recursive = TRUE, force = TRUE)
  }
  fs::dir_create(out_dir)
  paths$outputPath <- out_dir
  ## Scratch is transient. Isolate this run in a unique subdir under `paths$scratchPath`
  ## (so concurrent runs don't collide): a success removes it, an R-level failure keeps it
  ## (renamed `*.FAILED`) for inspection, and a killed process leaves the bare subdir. Before
  ## creating ours, sweep stale subdirs from earlier failed/killed runs once older than
  ## `scratch_retain_days`, so scratch never grows into long-term storage while recent failures
  ## stay inspectable. The base `scratchPath` stays in the (deterministic) target command; the
  ## per-run subdir is created here at run time.
  scratch_run <- NULL
  if (!is.null(paths$scratchPath)) {
    sweep_scratch(paths$scratchPath, retain_days = scratch_retain_days)
    scratch_run <- file.path(paths$scratchPath, basename(tempfile("run_")))
    dir.create(scratch_run, recursive = TRUE, showWarnings = FALSE)
    paths$scratchPath <- scratch_run
  }
  ## Bound terra's per-process memory so N concurrent crew workers on one node don't
  ## collectively OOM it. terra's default `memfrac` (0.6) is a fraction of RAM applied
  ## PER PROCESS with no cross-worker coordination, so N workers each hoarding rasters
  ## can far exceed total RAM (the OOM that SIGKILLed concurrent mainSim reps). Lower each
  ## worker's `memmax` to `mem_frac` * this node's RAM / `mem_workers`, lower GDAL's block
  ## cache to `gdal_cache_mb`, and point terra's scratch at the fast per-run subdir so any
  ## spill is local NVMe, not NFS. All three are put back when the run ends.
  local_memory_caps(
    mem_workers = mem_workers,
    mem_frac = mem_frac,
    gdal_cache_mb = gdal_cache_mb,
    tempdir = scratch_run
  )
  ok <- FALSE
  on.exit(finalize_scratch(scratch_run, ok), add = TRUE)
  local_gpkg_date()
  params <- no_module_cache(params, modules)
  result <- with_spades_safe_options(.options = .options, {
    if (!is.null(setup)) {
      setup()
    }
    if (!is.null(seed)) {
      set.seed(seed)
    }
    args <- list(
      times = times,
      params = params,
      modules = as.list(modules),
      objects = unpack_terra(objects),
      paths = paths
    )
    if (!is.null(inputs)) {
      args$inputs <- resolve_input_files(inputs)
    }
    ## an empty table (outputs_spec() naming nothing) is left out: SpaDES.core keeps it as it is,
    ## then stops because it lacks the columns of its own file table
    if (NROW(outputs)) {
      args$outputs <- outputs
    }
    if (!is.null(loadOrder)) {
      args$loadOrder <- loadOrder
    }
    if (!is.null(log_file)) {
      init_run_log(log_file)
      ## SCALAR `debug` (not a list): makes SpaDES emit the per-event trace as messages, and dodges
      ## the debug-as-list bugs entirely -- SpaDES.core#322 (`debugToVerbose()` -> vector ->
      ## `setPaths(silent = verbose <= 0)`) AND the unguarded `ifelse(debug < 1, ...)` in the event
      ## loop -- both of which crash simInit/spades when `debug` is a list. with_run_logging()
      ## captures those messages (the event trace + all SpaDES output) to `log_file`.
      args$debug <- 1L
    }
    run_one <- function() {
      sim <- call_by_name(quote(SpaDES.core::simInitAndSpades), args)
      extract_outputs(sim, plain = plain, base_dir = ".")
    }
    if (is.null(log_file)) run_one() else with_run_logging(run_one, log_file)
  })
  ok <- TRUE
  result
}

# Call `fun` (a quoted function name, e.g. `quote(SpaDES.core::simInitAndSpades)`) with `args` by
# name. do.call() writes each argument's value into the call it builds, so the values stay on the
# call stack for the whole run, and code that records sys.calls() copies them: parallelly stores
# sys.calls() on every cluster node, and future names a new cluster by serializing it, so a module
# that starts N workers serializes the stage's inputs N times. In one pipeline, 8 plot workers over a
# stage's 211 MiB of reporting polygons passed 2 GiB, and tools::md5sum() stopped with "long
# vectors not supported yet". Here the call holds only names, bound in a new environment.
call_by_name <- function(fun, args, envir = parent.frame()) {
  env <- list2env(args, parent = envir)
  eval(as.call(c(fun, sapply(names(args), as.name, simplify = FALSE))), env)
}

# Run the stage in a new R process (`launcher = "callr"`). The arguments go through a file, and
# the subprocess activates `renv_profile` before reading it: reading packed terra objects can load
# terra, which must then come from that profile's library. callr would otherwise reset the
# subprocess to this process's library paths after the project's .Rprofile has activated renv,
# which is why `renv/activate.R` is sourced again inside it.
run_in_subprocess <- function(args, renv_profile = NULL) {
  rlang::check_installed("callr")
  activate <- !is.null(renv_profile)
  if (activate && !file.exists(file.path("renv", "activate.R"))) {
    stop(
      "`renv_profile` needs renv/activate.R in the working directory, ",
      getwd(),
      ".",
      call. = FALSE
    )
  }
  args_file <- tempfile("run_simspades_", fileext = ".rds")
  on.exit(unlink(args_file), add = TRUE)
  saveRDS(args, args_file)
  env <- callr::rcmd_safe_env()
  if (activate) {
    env[["RENV_PROFILE"]] <- renv_profile
  }
  callr::r(
    subprocess_run,
    args = list(args_file = args_file, activate = activate),
    env = env,
    show = TRUE,
    stderr = "2>&1"
  )
}

# The subprocess's side. callr runs it with the global environment as its enclosure, so it names
# every function it uses with `::`.
subprocess_run <- function(args_file, activate) {
  if (activate) {
    source(file.path("renv", "activate.R"))
  }
  ## by name, as call_by_name() does, which callr's global enclosure cannot reach
  args <- readRDS(args_file)
  eval(
    as.call(c(
      quote(SpaDES.targets::run_simspades),
      sapply(names(args), as.name, simplify = FALSE)
    )),
    list2env(args)
  )
}

# Turn caching off for every module of the stage that does not set `.useCache`. The safe options
# switch reproducible's cache off, but SpaDES.core decides whether an event is cached from the
# module's own `.useCache`, whose default often names events (`c(".inputObjects", "init")`). With
# reproducible.useCache = FALSE that makes simInit() fail on SpaDES.core >= 3.2.1.9040
# (PredictiveEcology/SpaDES.core#506), and even before it fails the event goes through the
# cache-chaining setup. A module whose `.useCache` the caller set keeps its value.
no_module_cache <- function(params, modules) {
  if (is.null(params)) {
    params <- list()
  }
  for (m in unlist(modules)) {
    if (is.null(params[[m]])) {
      params[[m]] <- list()
    }
    if (is.null(params[[m]][[".useCache"]])) {
      params[[m]][[".useCache"]] <- FALSE
    }
  }
  params
}

# Prepare a per-run log: remove any stale log + sibling capture files from an earlier run of this
# stage (the log dir lives OUTSIDE the cleaned `out_dir`, so it would otherwise accumulate across
# re-runs) and (re)create the log directory. The run itself is invoked with a SCALAR `debug = 1`
# and its messages captured to the files by with_run_logging() -- see there.
init_run_log <- function(log_file) {
  sib <- run_log_siblings(log_file)
  unlink(unlist(sib, use.names = FALSE))
  fs::dir_create(dirname(sib$log))
  invisible(sib$log)
}

# The two capture files that sit beside a run's `.log`: warnings and an error backtrace.
#
# Paths are resolved to ABSOLUTE here, once, and this is the only place any of the three is
# constructed -- so no caller can reintroduce a relative one. These files are written from
# `withCallingHandlers()` handlers, which fire at the SIGNAL site: wherever the run happens to be
# standing when a condition is raised, not where the run started. `archive::archive_extract()`
# `setwd()`s to its destination for the whole extraction (so does any `prepInputs()` that unpacks
# an archive), and it drives a cli progress bar that signals a `message` from inside that window.
# With a project-relative `log_file` the handler's `cat()` then resolves under the *extraction*
# directory, fails with "cannot open the connection", and -- because the error is raised inside a
# calling handler, which truncates the handler stack -- takes out the caller's own `tryCatch()`
# with it. In one pipeline, that killed the extraction mid-write and left a 1.88 GB shapefile truncated,
# while the traceback write failed the same way and hid the cause. Resolving once, here, makes the
# run logger immune to any callee's working directory. Same reasoning as `resolve_input_files()`.
run_log_siblings <- function(log_file) {
  log_file <- as.character(fs::path_abs(log_file))
  list(
    log = log_file,
    warnings = sub("\\.log$", "_warnings.txt", log_file),
    traceback = sub("\\.log$", "_traceback.txt", log_file)
  )
}

# Run `fn()` while capturing to per-run files what the run emits. With `debug = 1` (set by the
# caller) SpaDES emits the event trace + informational output as MESSAGES; capture every message
# to `log_file` and muffle it, so the trace lands in the file (regardless of SpaDES.core's own,
# currently broken, file-appender routing) without also flooding the worker console. `warnings()`
# is unreliable (depends on `options(warn)`, caps at 50, misses `rlang`/`cli` classed conditions),
# so log EVERY warning as it is signalled to `*_warnings.txt` -- NOT muffled, so it still reaches
# the console. On error, capture an `rlang` backtrace at the signal site (base `traceback()` needs
# `.Traceback`, unset inside handled calls) to `*_traceback.txt`, then let the error propagate so
# the caller's scratch-finalize marks the run `.FAILED`.
with_run_logging <- function(fn, log_file) {
  sib <- run_log_siblings(log_file)
  withCallingHandlers(
    fn(),
    message = function(m) {
      cat(conditionMessage(m), file = sib$log, append = TRUE)
      invokeRestart("muffleMessage")
    },
    warning = function(w) {
      cat(
        sprintf("[%s] %s\n", format(Sys.time()), conditionMessage(w)),
        file = sib$warnings,
        append = TRUE
      )
    },
    error = function(e) {
      tb <- tryCatch(paste(format(rlang::trace_back()), collapse = "\n"), error = function(.) {
        paste(utils::capture.output(traceback()), collapse = "\n")
      })
      cat(
        sprintf("[%s] ERROR: %s\n\n%s\n", format(Sys.time()), conditionMessage(e), tb),
        file = sib$traceback,
        append = FALSE
      )
    }
  )
}

# Cap terra's memmax and point its temporary files at `tempdir` (cap_terra_memory()), and cap
# GDAL's block cache (cap_gdal_cache()), until `envir` ends; then put back the values they had.
# All three are process-wide, so without this a crew worker would keep one stage's settings for
# every stage it ran next (terra's tempdir used to be reset to R's tempdir(), dropping one the
# worker had chosen).
local_memory_caps <- function(
  mem_workers,
  mem_frac,
  gdal_cache_mb,
  tempdir = NULL,
  envir = parent.frame()
) {
  old <- terra::terraOptions(print = FALSE)
  old_cache <- terra::gdalCache()
  withr::defer(
    {
      try(terra::terraOptions(memmax = old$memmax), silent = TRUE)
      try(terra::gdalCache(old_cache), silent = TRUE)
      ## terra refuses, with a warning, a tempdir that no longer exists
      if (length(old$tempdir) == 1L && dir.exists(old$tempdir)) {
        try(terra::terraOptions(tempdir = old$tempdir), silent = TRUE)
      }
    },
    envir = envir
  )
  cap_terra_memory(mem_workers = mem_workers, mem_frac = mem_frac, tempdir = tempdir)
  cap_gdal_cache(gdal_cache_mb)
  invisible()
}

# Bound terra's per-process memory (`memmax`, GB) so that N crew workers sharing a
# node do not collectively OOM it, and direct terra's scratch to a fast local dir.
# `mem_workers` is the number of workers sharing the memory node_ram_gb() finds (so it
# is split among them): the workers on the node, or under a scheduler such as SLURM,
# the workers in one job; `NULL`/`<= 0`, or an undeterminable node RAM, leaves terra at
# its defaults. Only ever lowers `memmax`: terra's own default (16 GB in terra 1.9-50) is
# below the share of a large node, e.g. 0.5 * 976 / 15 = 32.5 GB for 15 workers.
# Idempotent; called once per run on the worker.
cap_terra_memory <- function(mem_workers, mem_frac = 0.5, tempdir = NULL) {
  if (!is.null(tempdir) && dir.exists(tempdir)) {
    try(terra::terraOptions(tempdir = tempdir), silent = TRUE)
  }
  if (is.null(mem_workers) || !is.finite(mem_workers) || mem_workers < 1) {
    return(invisible(NULL))
  }
  ram_gb <- node_ram_gb()
  if (is.na(ram_gb)) {
    return(invisible(NULL))
  }
  memmax <- min(max(1, mem_frac * ram_gb / mem_workers), terra_memmax())
  try(terra::terraOptions(memmax = memmax), silent = TRUE)
  invisible(memmax)
}

# terra's `memmax` in GB; `Inf` when it has none (terra reports that as -1).
terra_memmax <- function() {
  mm <- tryCatch(terra::terraOptions(print = FALSE)$memmax, error = function(e) NULL)
  if (length(mm) != 1L || is.na(mm) || mm <= 0) Inf else mm
}

# Lower GDAL's block cache to `mb` MB in this process, never raising it; `NULL` or `Inf` leaves it
# as it is. GDAL's default is 5% of RAM per process, and a crop of a GeoTIFF stored one full row
# per block (as the SCANFI rasters are) keeps every row it reads in that cache.
cap_gdal_cache <- function(mb) {
  if (is.null(mb) || is.infinite(mb)) {
    return(invisible(NULL))
  }
  current <- terra::gdalCache()
  if (mb < current) {
    terra::gdalCache(mb)
  }
  invisible(min(mb, current))
}

check_gdal_cache_mb <- function(x) {
  if (is.null(x) || (is.numeric(x) && length(x) == 1L && !is.na(x) && x > 0)) {
    return(invisible(x))
  }
  stop("`gdal_cache_mb` must be a single positive number (MB), `Inf`, or `NULL`.", call. = FALSE)
}

# Total memory (GB) available to this process: the smallest of physical RAM
# (`/proc/meminfo`) and the memory limits of the process's own cgroup and of every
# cgroup above it, up to the root (v2, and v1's memory controller). A container's
# limit is at the root of the tree it sees; a scheduler such as SLURM puts a job's
# limit on the job's own cgroup, below the root, so reading the root alone would size
# a job's workers to the whole node. `NA` if undeterminable. `root` prefixes every
# path, for tests.
node_ram_gb <- function(root = "") {
  read1 <- function(p, n) {
    if (!file.exists(p)) {
      return(character())
    }
    tryCatch(suppressWarnings(readLines(p, n = n)), error = function(e) character())
  }
  # "/a/b" -> c("", "/a", "/a/b"): a cgroup and every cgroup above it
  up <- function(path) {
    parts <- strsplit(path, "/", fixed = TRUE)[[1L]]
    parts <- parts[nzchar(parts)]
    c(
      "",
      vapply(
        seq_along(parts),
        function(k) paste0("/", paste(parts[seq_len(k)], collapse = "/")),
        ""
      )
    )
  }
  gb <- Inf
  line <- grep("^MemTotal:", read1(paste0(root, "/proc/meminfo"), 50L), value = TRUE)
  if (length(line)) {
    kb <- suppressWarnings(as.numeric(gsub("\\D", "", line[1L])))
    if (!is.na(kb)) gb <- min(gb, kb / 1024 / 1024)
  }
  # this process's cgroup: v2 "0::<path>"; v1 "<n>:<controllers>:<path>" with memory among them
  cg <- read1(paste0(root, "/proc/self/cgroup"), 100L)
  v1_memory <- "^[0-9]+:([^:]*,)?memory(,[^:]*)?:"
  v2 <- sub("^0::", "", grep("^0::", cg, value = TRUE))
  v1 <- sub(v1_memory, "", grep(v1_memory, cg, value = TRUE))
  files <- c(
    paste0(root, "/sys/fs/cgroup", up(if (length(v2)) v2[[1L]] else ""), "/memory.max"),
    paste0(
      root,
      "/sys/fs/cgroup/memory",
      up(if (length(v1)) v1[[1L]] else ""),
      "/memory.limit_in_bytes"
    )
  )
  for (p in files) {
    v <- read1(p, 1L)
    if (length(v) && grepl("^[0-9]+$", v[1L])) gb <- min(gb, as.numeric(v[1L]) / 1024^3)
  }
  if (is.finite(gb)) gb else NA_real_
}

# Reclaim stale per-run scratch subdirs left by earlier crashed (bare `run_*`) or
# failed (`run_*.FAILED`) runs once their last-modified time is older than
# `retain_days`, keeping transient scratch from becoming long-term storage while
# leaving recent failures available for inspection. A live run continuously
# touches its own subdir, so an age threshold will not reap an in-progress run.
sweep_scratch <- function(base, retain_days = 7) {
  if (is.null(base) || !dir.exists(base) || !is.finite(retain_days)) {
    return(invisible())
  }
  subs <- list.dirs(base, recursive = FALSE)
  subs <- subs[grepl("^run_[A-Za-z0-9]+(\\.FAILED)?$", basename(subs))]
  if (!length(subs)) {
    return(invisible())
  }
  stale <- subs[file.mtime(subs) < Sys.time() - retain_days * 86400]
  for (d in stale) {
    unlink(d, recursive = TRUE, force = TRUE)
  }
  invisible()
}

# Resolve a finished run's scratch subdir: a success (`ok`) removes it; a failure
# keeps it for inspection, renamed `*.FAILED` (reclaimed later by `sweep_scratch()`).
finalize_scratch <- function(scratch_run, ok) {
  if (is.null(scratch_run) || !dir.exists(scratch_run)) {
    return(invisible())
  }
  if (isTRUE(ok)) {
    unlink(scratch_run, recursive = TRUE, force = TRUE)
  } else {
    failed <- paste0(scratch_run, ".FAILED")
    if (suppressWarnings(file.rename(scratch_run, failed))) {
      cli::cli_alert_warning("Run failed; scratch kept for inspection: {.path {failed}}")
    }
  }
  invisible()
}

# `sim_inputs()` keeps a manifest's file paths PROJECT-relative (portable across
# nodes and the shared store). `SpaDES.core::simInit(inputs=)`, however, resolves
# a relative `file` against `inputPath`, which would send a project-relative
# `outputs/preamble/x.tif` to `inputs/outputs/preamble/x.tif` (the upstream files
# live in `outputs/`, a sibling of `inputs/`). Resolve each relative path to an
# absolute one against the working directory -- the project root on a worker --
# so simInit reads the real file; absolute paths are left untouched. The stored
# manifest stays project-relative; only the in-flight `simInit()` call sees the
# absolute path.
resolve_input_files <- function(inputs) {
  if (is.data.frame(inputs) && "file" %in% names(inputs) && nrow(inputs)) {
    rel <- !fs::is_absolute_path(inputs$file)
    inputs$file[rel] <- as.character(fs::path_abs(inputs$file[rel]))
  }
  inputs
}
