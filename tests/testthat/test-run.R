test_that("run_simspades directs saved outputs to out_dir", {
  base <- withr::local_tempdir()
  out_dir <- file.path(base, "outputs", "preamble")
  used <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      used <<- paths$outputPath
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = out_dir)

  expect_identical(used, out_dir)
  expect_true(dir.exists(out_dir))
})

test_that("run_simspades clears out_dir before a run (re-run safety)", {
  out_dir <- withr::local_tempdir()
  writeLines("old", file.path(out_dir, "stale.tif"))
  saw_leftover <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      saw_leftover <<- file.exists(file.path(paths$outputPath, "stale.tif"))
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = out_dir)

  expect_false(saw_leftover)
  expect_true(dir.exists(out_dir))
})

test_that("run_simspades keeps out_dir contents when clean_out_dir = FALSE", {
  # a post-processing stage points out_dir at the shared parent that HOLDS the
  # per-rep sub-dirs it reads; wiping would delete the very outputs it aggregates.
  out_dir <- withr::local_tempdir()
  writeLines("rep-output", file.path(out_dir, "rep01_keep.tif"))
  saw_leftover <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      saw_leftover <<- file.exists(file.path(paths$outputPath, "rep01_keep.tif"))
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = out_dir, clean_out_dir = FALSE)

  expect_true(saw_leftover) # rep outputs preserved for the summary to read
  expect_true(dir.exists(out_dir))
})

test_that("run_simspades runs each phase in a per-run scratch subdir, removed on a successful run", {
  base <- withr::local_tempdir()
  used <- NULL
  existed_during <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      used <<- paths$scratchPath
      existed_during <<- dir.exists(used)
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = withr::local_tempdir(), paths = list(scratchPath = base))

  expect_match(used, base, fixed = TRUE)
  expect_true(existed_during)
  expect_false(dir.exists(used))
})

test_that("run_simspades keeps the scratch subdir (renamed .FAILED) when the run errors", {
  base <- withr::local_tempdir()
  used <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      used <<- paths$scratchPath
      stop("boom")
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  err <- tryCatch(
    run_simspades(
      modules = "m",
      out_dir = withr::local_tempdir(),
      paths = list(scratchPath = base)
    ),
    error = function(e) conditionMessage(e)
  )

  expect_match(err, "boom")
  expect_false(dir.exists(used)) # original subdir renamed away
  expect_true(dir.exists(paste0(used, ".FAILED"))) # kept for inspection
})

test_that("sweep_scratch reclaims stale run dirs past retain_days, keeping recent and non-matching", {
  base <- withr::local_tempdir()
  old_run <- file.path(base, "run_deadbeef")
  old_failed <- file.path(base, "run_cafef00d.FAILED")
  fresh_run <- file.path(base, "run_12345abc")
  other <- file.path(base, "keep_me")
  for (d in c(old_run, old_failed, fresh_run, other)) {
    dir.create(d)
  }
  Sys.setFileTime(old_run, Sys.time() - 10 * 86400)
  Sys.setFileTime(old_failed, Sys.time() - 10 * 86400)

  sweep_scratch(base, retain_days = 7)

  expect_false(dir.exists(old_run)) # stale crash-orphan removed
  expect_false(dir.exists(old_failed)) # stale .FAILED removed
  expect_true(dir.exists(fresh_run)) # recent run kept
  expect_true(dir.exists(other)) # non-matching dir untouched
})

test_that("sweep_scratch with retain_days = Inf is a no-op", {
  base <- withr::local_tempdir()
  old_run <- file.path(base, "run_deadbeef")
  dir.create(old_run)
  Sys.setFileTime(old_run, Sys.time() - 100 * 86400)

  sweep_scratch(base, retain_days = Inf)

  expect_true(dir.exists(old_run))
})

test_that("finalize_scratch removes scratch on success and renames to .FAILED on failure", {
  base <- withr::local_tempdir()
  ok_dir <- file.path(base, "run_okok")
  fail_dir <- file.path(base, "run_failfail")
  dir.create(ok_dir)
  dir.create(fail_dir)

  finalize_scratch(ok_dir, ok = TRUE)
  finalize_scratch(fail_dir, ok = FALSE)

  expect_false(dir.exists(ok_dir))
  expect_false(dir.exists(fail_dir))
  expect_true(dir.exists(paste0(fail_dir, ".FAILED")))
})

test_that("finalize_scratch is a no-op for NULL or a missing subdir", {
  expect_invisible(finalize_scratch(NULL, ok = TRUE))
  expect_invisible(finalize_scratch(file.path(tempdir(), "no-such-run"), ok = FALSE))
})

test_that("run_simspades leaves scratchPath unset when it is not supplied", {
  used <- "unset"
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      used <<- paths$scratchPath
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(
    modules = "m",
    out_dir = withr::local_tempdir(),
    paths = list(modulePath = "modules")
  )

  expect_null(used)
})

test_that("resolve_input_files makes relative input files absolute, leaving absolute ones", {
  inputs <- data.frame(
    file = c("outputs/preamble/x.tif", "/already/abs.tif"),
    objectName = c("x", "y"),
    stringsAsFactors = FALSE
  )
  out <- resolve_input_files(inputs)
  expect_identical(out$file[[1]], as.character(fs::path_abs("outputs/preamble/x.tif")))
  expect_identical(out$file[[2]], "/already/abs.tif")
})

test_that("run_simspades resolves inputs file paths to absolute at the simInit boundary", {
  seen <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      seen <<- list(...)$inputs
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  inputs <- data.frame(file = "outputs/preamble/x.tif", objectName = "x", stringsAsFactors = FALSE)
  run_simspades(modules = "m", out_dir = withr::local_tempdir(), inputs = inputs)

  expect_identical(seen$file, as.character(fs::path_abs("outputs/preamble/x.tif")))
})

test_that("run_simspades passes loadOrder through to simInitAndSpades, omitting it when NULL", {
  seen <- list()
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      seen <<- list(...)
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = c("a", "b"), out_dir = withr::local_tempdir(), loadOrder = c("b", "a"))
  expect_identical(seen$loadOrder, c("b", "a"))

  run_simspades(modules = "a", out_dir = withr::local_tempdir())
  expect_false("loadOrder" %in% names(seen))
})

test_that("run_simspades sets .useCache = FALSE for each module that does not set it", {
  seen <- list()
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      seen <<- list(...)
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(
    modules = c("a", "b", "c"),
    out_dir = withr::local_tempdir(),
    params = list(a = list(x = 1), b = list(.useCache = "init"))
  )
  expect_identical(seen$params$a, list(x = 1, .useCache = FALSE))
  expect_identical(seen$params$b$.useCache, "init")
  expect_identical(seen$params$c, list(.useCache = FALSE))
})

test_that("run_simspades runs a module whose .useCache default names events", {
  ## PredictiveEcology/SpaDES.core#506: without the guard, simInit() stops with "argument is of
  ## length zero" on SpaDES.core >= 3.2.1.9041 under reproducible.useCache = FALSE
  skip_if_not_installed("SpaDES.core")
  d <- withr::local_tempdir()
  dir.create(file.path(d, "tiny"))
  writeLines(
    c(
      "defineModule(sim, list(name = 'tiny', description = '', keywords = '', authors = person('a', 'b'),",
      "  childModules = character(0), version = list(tiny = '0.0.1'), timeframe = as.POSIXlt(c(NA, NA)),",
      "  timeunit = 'year', citation = list(), documentation = list(), reqdPkgs = list(),",
      "  parameters = rbind(defineParameter('.useCache', 'character', c('.inputObjects', 'init'), NA, NA, 'x')),",
      "  inputObjects = bindrows(expectsInput('a', 'numeric', 'x')),",
      "  outputObjects = bindrows(createsOutput('b', 'numeric', 'x'))))",
      "doEvent.tiny <- function(sim, eventTime, eventType) { if (eventType == 'init') sim$b <- 1; invisible(sim) }",
      ".inputObjects <- function(sim) { if (!suppliedElsewhere('a', sim)) sim$a <- 2; invisible(sim) }"
    ),
    file.path(d, "tiny", "tiny.R")
  )
  res <- run_simspades(
    modules = "tiny",
    out_dir = withr::local_tempdir(),
    plain = "b",
    paths = list(
      modulePath = d,
      inputPath = withr::local_tempdir(),
      cachePath = withr::local_tempdir()
    )
  )
  expect_identical(res$b, 1)
})

test_that("node_ram_gb returns positive RAM (or NA off Linux)", {
  gb <- node_ram_gb()
  if (!is.na(gb)) {
    expect_gt(gb, 0)
  } else {
    expect_true(is.na(gb))
  }
})

## A stand-in for the filesystem node_ram_gb() reads, deleted when `env` ends: /proc/meminfo with
## `mem_total_gb`, /proc/self/cgroup holding the `cgroup` lines, and `limits` (a named list: file
## path below the root -> its content, bytes or "max").
fake_proc_root <- function(
  mem_total_gb = 755.4,
  cgroup = character(),
  limits = list(),
  env = parent.frame()
) {
  root <- withr::local_tempdir(.local_envir = env)
  dir.create(file.path(root, "proc", "self"), recursive = TRUE)
  writeLines(
    sprintf("MemTotal:       %.0f kB", mem_total_gb * 1024^2),
    file.path(root, "proc", "meminfo")
  )
  writeLines(cgroup, file.path(root, "proc", "self", "cgroup"))
  for (p in names(limits)) {
    f <- file.path(root, p)
    dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE)
    writeLines(as.character(limits[[p]]), f)
  }
  root
}

## `x` GiB as the bytes a cgroup limit file holds
gib_bytes <- function(x) format(x * 1024^3, scientific = FALSE)

test_that("node_ram_gb takes a SLURM job's limit from the job's own cgroup (v2), below the root", {
  job <- "sys/fs/cgroup/system.slice/slurmstepd.scope/job_1"
  limits <- list("max", "max", "max", gib_bytes(8), "max", "max", "max")
  names(limits) <- c(
    "sys/fs/cgroup/memory.max",
    "sys/fs/cgroup/system.slice/memory.max",
    "sys/fs/cgroup/system.slice/slurmstepd.scope/memory.max",
    file.path(job, "memory.max"),
    file.path(job, "step_batch", "memory.max"),
    file.path(job, "step_batch", "user", "memory.max"),
    file.path(job, "step_batch", "user", "task_0", "memory.max")
  )
  root <- fake_proc_root(
    cgroup = "0::/system.slice/slurmstepd.scope/job_1/step_batch/user/task_0",
    limits = limits
  )
  expect_equal(node_ram_gb(root), 8)
})

test_that("node_ram_gb takes the job's limit from the memory controller's cgroup (v1)", {
  root <- fake_proc_root(
    cgroup = c(
      "12:cpu,cpuacct:/slurm/uid_1/job_1/step_batch/task_0",
      "11:memory:/slurm/uid_1/job_1/step_batch/task_0"
    ),
    limits = list(
      ## v1's "no limit" is a very large number
      "sys/fs/cgroup/memory/memory.limit_in_bytes" = "9223372036854771712",
      "sys/fs/cgroup/memory/slurm/uid_1/job_1/memory.limit_in_bytes" = gib_bytes(12),
      "sys/fs/cgroup/memory/slurm/uid_1/job_1/step_batch/task_0/memory.limit_in_bytes" = "9223372036854771712"
    )
  )
  expect_equal(node_ram_gb(root), 12)
})

test_that("node_ram_gb takes a container's limit at the root, and the smallest of all", {
  ## a container: its own cgroup is the root
  root <- fake_proc_root(cgroup = "0::/", limits = list("sys/fs/cgroup/memory.max" = gib_bytes(16)))
  expect_equal(node_ram_gb(root), 16)
  ## physical memory smaller than the job's limit
  root <- fake_proc_root(
    mem_total_gb = 4,
    cgroup = "0::/job_1",
    limits = list("sys/fs/cgroup/job_1/memory.max" = gib_bytes(8))
  )
  expect_equal(node_ram_gb(root), 4)
})

test_that("node_ram_gb falls back to physical memory, and is NA when nothing is readable", {
  ## no limit anywhere
  root <- fake_proc_root(
    cgroup = "0::/user.slice/user-1.slice",
    limits = list("sys/fs/cgroup/memory.max" = "max", "sys/fs/cgroup/user.slice/memory.max" = "max")
  )
  expect_equal(node_ram_gb(root), 755.4)
  ## no /proc/self/cgroup: the root's limit still counts
  root <- fake_proc_root(limits = list("sys/fs/cgroup/memory.max" = gib_bytes(32)))
  unlink(file.path(root, "proc", "self", "cgroup"))
  expect_equal(node_ram_gb(root), 32)
  expect_identical(node_ram_gb(withr::local_tempdir()), NA_real_)
})

## Set terra's memmax (GB) and GDAL's block cache (MB) when given, and put back the values they had
## when `env` ends: both are process-wide, so a test must not leave them to the next.
local_memory_settings <- function(memmax = NULL, gdal_cache_mb = NULL, env = parent.frame()) {
  old_memmax <- terra::terraOptions(print = FALSE)$memmax
  old_cache <- terra::gdalCache()
  withr::defer(
    {
      terra::terraOptions(memmax = old_memmax)
      terra::gdalCache(old_cache)
    },
    envir = env
  )
  if (!is.null(memmax)) {
    terra::terraOptions(memmax = memmax)
  }
  if (!is.null(gdal_cache_mb)) {
    terra::gdalCache(gdal_cache_mb)
  }
  invisible()
}

memmax_now <- function() terra::terraOptions(print = FALSE)$memmax

test_that("cap_terra_memory lowers terra's memmax to mem_frac * RAM / mem_workers", {
  local_memory_settings(memmax = 16)
  testthat::local_mocked_bindings(node_ram_gb = function(...) 64)
  expect_equal(cap_terra_memory(mem_workers = 4L, mem_frac = 0.5), 8)
  expect_equal(memmax_now(), 8)
})

test_that("cap_terra_memory never raises terra's memmax", {
  ## mainSim's 15 workers on a 976 GB node: 0.5 * 976 / 15 = 32.5 GB, twice terra's default 16 GB
  local_memory_settings(memmax = 16)
  testthat::local_mocked_bindings(node_ram_gb = function(...) 976)
  expect_equal(cap_terra_memory(mem_workers = 15L, mem_frac = 0.5), 16)
  expect_equal(memmax_now(), 16)
})

test_that("cap_terra_memory caps a memmax that terra leaves unlimited", {
  local_memory_settings(memmax = -1) # terra reports no limit as -1
  testthat::local_mocked_bindings(node_ram_gb = function(...) 64)
  expect_equal(cap_terra_memory(mem_workers = 4L, mem_frac = 0.5), 8)
  expect_equal(memmax_now(), 8)
})

test_that("cap_terra_memory is a no-op when mem_workers is NULL", {
  local_memory_settings(memmax = 16)
  expect_null(cap_terra_memory(mem_workers = NULL))
  expect_equal(memmax_now(), 16)
})

test_that("cap_gdal_cache lowers GDAL's block cache, never raising it", {
  local_memory_settings(gdal_cache_mb = 2048)
  expect_equal(cap_gdal_cache(512), 512)
  expect_equal(terra::gdalCache(), 512)
  terra::gdalCache(256)
  expect_equal(cap_gdal_cache(512), 256)
  expect_equal(terra::gdalCache(), 256)
})

test_that("cap_gdal_cache leaves the cache as it is for NULL or Inf", {
  local_memory_settings(gdal_cache_mb = 2048)
  cap_gdal_cache(NULL)
  expect_equal(terra::gdalCache(), 2048)
  cap_gdal_cache(Inf)
  expect_equal(terra::gdalCache(), 2048)
})

## run_simspades() with SpaDES.core mocked, returning terra's memmax and GDAL's cache size as the
## simulation saw them
memory_during_run <- function(..., fail = FALSE) {
  seen <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(...) {
      seen <<- c(memmax = memmax_now(), gdal_cache_mb = terra::gdalCache())
      if (fail) {
        stop("boom")
      }
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())
  try(run_simspades(modules = "m", out_dir = withr::local_tempdir(), ...), silent = TRUE)
  seen
}

test_that("run_simspades caps terra's memmax and GDAL's cache for the run only", {
  local_memory_settings(memmax = 16, gdal_cache_mb = 2048)
  withr::local_options(SpaDES.targets.gdal_cache_mb = NULL)
  testthat::local_mocked_bindings(node_ram_gb = function(...) 64)

  expect_equal(memory_during_run(mem_workers = 4L), c(memmax = 8, gdal_cache_mb = 512))
  expect_equal(memmax_now(), 16)
  expect_equal(terra::gdalCache(), 2048)
})

test_that("run_simspades restores terra's memmax and GDAL's cache after a failed run", {
  local_memory_settings(memmax = 16, gdal_cache_mb = 2048)
  withr::local_options(SpaDES.targets.gdal_cache_mb = NULL)
  testthat::local_mocked_bindings(node_ram_gb = function(...) 64)

  expect_equal(memory_during_run(mem_workers = 4L, fail = TRUE), c(memmax = 8, gdal_cache_mb = 512))
  expect_equal(memmax_now(), 16)
  expect_equal(terra::gdalCache(), 2048)
})

test_that("run_simspades points terra at the run's scratch, then back to the tempdir it had", {
  ## terra's tempdir is process-wide: setting it to R's tempdir() after the run dropped one the
  ## worker had chosen, such as a fast local disk, for every stage it ran next
  old <- terra::terraOptions(print = FALSE)$tempdir
  withr::defer(terra::terraOptions(tempdir = old))
  own <- withr::local_tempdir()
  terra::terraOptions(tempdir = own)
  base <- withr::local_tempdir()
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  for (fail in c(FALSE, TRUE)) {
    seen <- NULL
    testthat::local_mocked_bindings(
      simInitAndSpades = function(..., paths) {
        seen <<- c(scratch = paths$scratchPath, terra = terra::terraOptions(print = FALSE)$tempdir)
        if (fail) {
          stop("boom")
        }
        list()
      },
      .package = "SpaDES.core"
    )
    try(
      run_simspades(
        modules = "m",
        out_dir = withr::local_tempdir(),
        paths = list(scratchPath = base)
      ),
      silent = TRUE
    )
    expect_identical(seen[["terra"]], seen[["scratch"]])
    expect_identical(terra::terraOptions(print = FALSE)$tempdir, own)
  }
})

test_that("run_simspades leaves terra's memmax alone without mem_workers", {
  local_memory_settings(memmax = 16, gdal_cache_mb = 2048)
  expect_equal(memory_during_run()[["memmax"]], 16)
})

test_that("run_simspades takes the GDAL cache cap from its argument, or the option at run time", {
  local_memory_settings(gdal_cache_mb = 4096)
  withr::local_options(SpaDES.targets.gdal_cache_mb = 1024)

  expect_equal(memory_during_run()[["gdal_cache_mb"]], 1024)
  expect_equal(memory_during_run(gdal_cache_mb = 300)[["gdal_cache_mb"]], 300)
  expect_equal(memory_during_run(gdal_cache_mb = Inf)[["gdal_cache_mb"]], 4096)
  expect_equal(terra::gdalCache(), 4096)
})

test_that("run_simspades refuses a GDAL cache cap that is not one positive number", {
  for (bad in list(0, -1, "512", c(256, 512), NA_real_)) {
    expect_error(
      run_simspades(modules = "m", gdal_cache_mb = bad),
      "must be a single positive number"
    )
  }
})

test_that("launcher = 'callr' hands the subprocess the GDAL cache cap this process resolved", {
  withr::local_options(SpaDES.targets.gdal_cache_mb = 1024)
  seen <- NULL
  testthat::local_mocked_bindings(run_in_subprocess = function(args, renv_profile) {
    seen <<- args
    "manifest"
  })
  run_simspades(modules = "m", out_dir = "o", launcher = "callr")
  expect_identical(seen$gdal_cache_mb, 1024)
})

test_that("run_simspades runs with scalar debug = 1 + creates the log dir when log_file set", {
  base <- withr::local_tempdir()
  log_file <- file.path(base, "logs", "preamble.log")
  seen <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      seen <<- list(...)$debug
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = withr::local_tempdir(), log_file = log_file)

  expect_identical(seen, 1L) # scalar debug (NOT a list): dodges the debug-as-list SpaDES.core bugs
  expect_true(dir.exists(dirname(log_file))) # log dir created
})

test_that("run_simspades passes no debug when log_file is NULL", {
  saw_debug <- "unset"
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      saw_debug <<- "debug" %in% ...names()
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = withr::local_tempdir())
  expect_false(saw_debug)
})

test_that("run_simspades captures each warning signalled during the run to *_warnings.txt", {
  base <- withr::local_tempdir()
  log_file <- file.path(base, "logs", "s.log")
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      warning("a deprecation happened") # base warning
      rlang::warn("an rlang warning too") # classed rlang warning (inherits 'warning')
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  suppressWarnings(run_simspades(
    modules = "m",
    out_dir = withr::local_tempdir(),
    log_file = log_file
  ))

  wf <- sub("\\.log$", "_warnings.txt", log_file)
  expect_true(file.exists(wf))
  captured <- paste(readLines(wf), collapse = "\n")
  expect_match(captured, "a deprecation happened")
  expect_match(captured, "an rlang warning too") # rlang/cli warnings captured, unlike warnings()
})

test_that("run_simspades writes a backtrace to *_traceback.txt on error and still errors", {
  base <- withr::local_tempdir()
  log_file <- file.path(base, "logs", "s.log")
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) stop("kaboom"),
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  expect_error(
    run_simspades(modules = "m", out_dir = withr::local_tempdir(), log_file = log_file),
    "kaboom"
  )
  tf <- sub("\\.log$", "_traceback.txt", log_file)
  expect_true(file.exists(tf))
  expect_match(paste(readLines(tf), collapse = "\n"), "kaboom")
})

test_that("init_run_log removes stale sibling captures and creates the log dir", {
  base <- withr::local_tempdir()
  log_file <- file.path(base, "logs", "s.log")
  dir.create(dirname(log_file), recursive = TRUE)
  writeLines("old", log_file)
  writeLines("old", sub("\\.log$", "_warnings.txt", log_file))

  ret <- init_run_log(log_file)

  expect_false(file.exists(sub("\\.log$", "_warnings.txt", log_file))) # stale removed
  expect_false(file.exists(log_file)) # stale log removed too
  expect_true(dir.exists(dirname(log_file)))
  ## returns the ABSOLUTE, tidied path (invisibly; no debug list) -- compare like with like: a raw
  ## tempdir path has backslashes on Windows and a doubled `//` on macOS, which path_abs() tidies
  expect_identical(ret, as.character(fs::path_abs(log_file)))
})

test_that("run_simspades captures messages (the debug=1 event trace) to the log file", {
  base <- withr::local_tempdir()
  log_file <- file.path(base, "logs", "s.log")
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., paths) {
      message("frSprd:burn total elpsd") # SpaDES emits the event trace as messages under debug = 1
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = withr::local_tempdir(), log_file = log_file)

  expect_true(file.exists(log_file))
  expect_match(paste(readLines(log_file), collapse = "\n"), "frSprd:burn total elpsd")
})

test_that("run log paths are absolute, so a callee's setwd() cannot break logging", {
  ## The bug this locks down: these files are written from calling handlers, which fire at the
  ## SIGNAL site. `archive::archive_extract()` setwd()s to its destination for the whole
  ## extraction and signals cli progress messages from inside that window, so a project-relative
  ## log path resolved under the extraction dir and cat() died with "cannot open the connection"
  ## -- from inside the message handler, which truncates the handler stack and takes out the
  ## caller's own tryCatch() too. In one pipeline, that left a 1.88 GB shapefile truncated.
  sib <- run_log_siblings(file.path("outputs", "sa", "logs", "run.log"))

  expect_true(fs::is_absolute_path(sib$log))
  expect_true(fs::is_absolute_path(sib$warnings))
  expect_true(fs::is_absolute_path(sib$traceback))
  expect_match(sib$warnings, "_warnings\\.txt$")
  expect_match(sib$traceback, "_traceback\\.txt$")
})

test_that("with_run_logging() still captures messages after the run changes directory", {
  wd <- withr::local_tempdir()
  withr::local_dir(wd)
  elsewhere <- withr::local_tempdir()

  log_file <- file.path("logs", "run.log") ## RELATIVE, as every _targets.R stage passes it
  init_run_log(log_file)

  ## emulate archive::archive_extract(): setwd() into another directory, signal a message from
  ## inside that window, then restore. Before the fix the handler's cat() errored here.
  expect_no_error(with_run_logging(
    function() {
      old <- setwd(elsewhere)
      on.exit(setwd(old), add = TRUE)
      message("progress from inside the extraction directory")
      "done"
    },
    log_file
  ))

  expect_true(file.exists(file.path(wd, "logs", "run.log")))
  expect_match(
    paste(readLines(file.path(wd, "logs", "run.log")), collapse = "\n"),
    "progress from inside the extraction directory"
  )
})

test_that("run_simspades unpacks terra objects passed in `objects`", {
  got <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(..., objects) {
      got <<- objects
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())
  v <- terra::vect("POINT (0 0)", crs = "EPSG:3978")

  run_simspades(
    modules = "m",
    objects = list(disturbanceList = list(mining = terra::wrap(v))),
    out_dir = withr::local_tempdir()
  )

  expect_s4_class(got$disturbanceList$mining, "SpatVector")
})

test_that("run_simspades passes its arguments by name, keeping their values off the call stack", {
  ## parallelly stores sys.calls() on every cluster node and future serializes the cluster to name
  ## it, so a value on the stack is copied once per worker: 8 plot workers over 211 MiB of inputs
  ## passed 2 GiB, and tools::md5sum() stopped with "long vectors not supported yet"
  seen <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(...) {
      seen <<- list(
        call = sys.call(),
        stack = length(serialize(sys.calls(), NULL)),
        args = list(...)
      )
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())
  big <- list(x = stats::runif(1e6))

  run_simspades(modules = "m", objects = list(x = 1), out_dir = withr::local_tempdir())
  small <- seen$stack
  run_simspades(modules = "m", objects = big, out_dir = withr::local_tempdir())

  expect_true(all(vapply(as.list(seen$call)[-1], is.symbol, logical(1))))
  expect_lt(seen$stack - small, length(serialize(big, NULL)) / 2)
  expect_identical(seen$args$objects, big)
})

test_that("run_simspades fixes the GeoPackage write date for the run only", {
  withr::local_envvar(OGR_CURRENT_DATE = NA)
  seen <- NULL
  testthat::local_mocked_bindings(
    simInitAndSpades = function(...) {
      seen <<- Sys.getenv("OGR_CURRENT_DATE")
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())
  run_simspades(modules = "m", out_dir = withr::local_tempdir())
  expect_identical(seen, "2000-01-01T00:00:00.000Z")
  expect_identical(Sys.getenv("OGR_CURRENT_DATE", NA), NA_character_)
})

test_that("launcher = 'callr' hands every run argument to the subprocess", {
  seen <- NULL
  testthat::local_mocked_bindings(run_in_subprocess = function(args, renv_profile) {
    seen <<- list(args = args, renv_profile = renv_profile)
    "manifest"
  })

  res <- run_simspades(
    modules = "m",
    out_dir = "o",
    seed = 1L,
    launcher = "callr",
    renv_profile = "landr"
  )

  expect_identical(res, "manifest")
  expect_identical(seen$renv_profile, "landr")
  expect_identical(seen$args$seed, 1L)
  ## an argument added to run_simspades() but not to this list would be dropped in a subprocess
  expect_setequal(
    names(seen$args),
    setdiff(names(formals(run_simspades)), c("fingerprint", "launcher", "renv_profile"))
  )
})

test_that("renv_profile needs the callr launcher, and setup must be a function", {
  expect_error(run_simspades(modules = "m", renv_profile = "landr"), "launcher")
  expect_error(run_simspades(modules = "m", setup = "login"), "function")
})

test_that("setup runs under the safe options, before the seed is set", {
  withr::local_preserve_seed()
  seen <- list()
  testthat::local_mocked_bindings(
    simInitAndSpades = function(...) {
      seen$draw <<- stats::runif(1)
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = withr::local_tempdir(), seed = 42L, setup = function() {
    seen$use_cache <<- getOption("reproducible.useCache")
    stats::runif(5) ## must not move the run's random-number stream
  })

  set.seed(42L)
  expect_identical(seen$draw, stats::runif(1))
  expect_false(seen$use_cache)
})

test_that("run_in_subprocess sets the renv profile and passes the arguments through a file", {
  skip_if_not_installed("callr")
  withr::local_dir(withr::local_tempdir())
  dir.create("renv")
  writeLines("", file.path("renv", "activate.R"))
  seen <- NULL
  testthat::local_mocked_bindings(
    r = function(func, args, env, ...) {
      seen <<- list(args = args, env = env, saved = readRDS(args$args_file))
      "manifest"
    },
    .package = "callr"
  )

  res <- run_in_subprocess(list(modules = "m"), renv_profile = "landr")

  expect_identical(res, "manifest")
  expect_identical(seen$env[["RENV_PROFILE"]], "landr")
  expect_true(seen$args$activate)
  expect_identical(seen$saved, list(modules = "m"))
  expect_false(file.exists(seen$args$args_file)) # removed once the subprocess returns
})

test_that("run_in_subprocess refuses a profile it has no renv/activate.R for", {
  skip_if_not_installed("callr")
  withr::local_dir(withr::local_tempdir())
  expect_error(run_in_subprocess(list(), renv_profile = "landr"), "activate.R")
})

test_that("subprocess_run activates renv, then runs the stage with the saved arguments", {
  withr::local_dir(withr::local_tempdir())
  dir.create("renv")
  writeLines("options(SpaDES.targets.test_activated = TRUE)", file.path("renv", "activate.R"))
  withr::local_options(SpaDES.targets.test_activated = NULL)
  f <- withr::local_tempfile(fileext = ".rds")
  saveRDS(list(modules = "m", seed = 2L), f)
  seen <- NULL
  testthat::local_mocked_bindings(run_simspades = function(...) {
    seen <<- list(
      args = list(...),
      call = sys.call(),
      activated = getOption("SpaDES.targets.test_activated")
    )
    "manifest"
  })

  expect_identical(subprocess_run(f, activate = TRUE), "manifest")
  expect_true(seen$activated)
  expect_identical(seen$args, list(modules = "m", seed = 2L))
  ## by name, so the saved values are not written into the call (see call_by_name())
  expect_identical(as.list(seen$call)[-1], list(modules = quote(modules), seed = quote(seed)))
})

test_that("launcher = 'callr' runs the stage, and setup, in another R process", {
  skip_if_not_installed("SpaDES.core")
  skip_if_not_installed("callr")
  ## the subprocess loads SpaDES.targets from the library, so this needs the package installed
  skip_if(!nzchar(Sys.getenv("_R_CHECK_PACKAGE_NAME_")), "needs the installed package")
  d <- withr::local_tempdir()
  dir.create(file.path(d, "where"))
  writeLines(
    c(
      "defineModule(sim, list(name = 'where', description = '', keywords = '', authors = person('a', 'b'),",
      "  childModules = character(0), version = list(where = '0.0.1'), timeframe = as.POSIXlt(c(NA, NA)),",
      "  timeunit = 'year', citation = list(), documentation = list(), reqdPkgs = list(),",
      "  parameters = rbind(defineParameter('.useCache', 'logical', FALSE, NA, NA, 'x')),",
      "  inputObjects = bindrows(expectsInput('r', 'SpatRaster', 'x')),",
      "  outputObjects = bindrows(createsOutput('pids', 'integer', 'x'),",
      "                           createsOutput('src', 'character', 'x'))))",
      "doEvent.where <- function(sim, eventTime, eventType) {",
      "  if (eventType == 'init') {",
      "    sim$pids <- c(sim = Sys.getpid(), setup = as.integer(Sys.getenv('SPADES_TARGETS_SETUP_PID')))",
      "    sim$src <- terra::sources(sim$r)",
      "  }",
      "  invisible(sim)",
      "}"
    ),
    file.path(d, "where", "where.R")
  )
  tif <- withr::local_tempfile(fileext = ".tif")
  terra::writeRaster(terra::rast(nrows = 2, ncols = 2, vals = 1:4), tif)

  res <- run_simspades(
    modules = "where",
    objects = list(r = terra::rast(tif)),
    plain = c("pids", "src"),
    out_dir = withr::local_tempdir(),
    paths = list(
      modulePath = d,
      inputPath = withr::local_tempdir(),
      cachePath = withr::local_tempdir()
    ),
    setup = function() Sys.setenv(SPADES_TARGETS_SETUP_PID = Sys.getpid()),
    launcher = "callr"
  )

  expect_false(res$pids[["sim"]] == Sys.getpid())
  expect_identical(res$pids[["setup"]], res$pids[["sim"]])
  expect_identical(res$src, terra::sources(terra::rast(tif))) # read from its file, not copied
})

test_that("run_simspades passes simInitAndSpades() no outputs table when outputs_spec() names nothing", {
  got <- list()
  testthat::local_mocked_bindings(
    simInitAndSpades = function(...) {
      got[[length(got) + 1L]] <<- names(list(...))
      list()
    },
    .package = "SpaDES.core"
  )
  testthat::local_mocked_bindings(extract_outputs = function(...) list())

  run_simspades(modules = "m", out_dir = withr::local_tempdir(), outputs = outputs_spec())
  run_simspades(modules = "m", out_dir = withr::local_tempdir(), outputs = outputs_spec(rds = "x"))

  expect_false("outputs" %in% got[[1L]])
  expect_true("outputs" %in% got[[2L]])
})

test_that("run_simspades runs a stage that saves nothing, with outputs = outputs_spec()", {
  ## SpaDES.core keeps an empty outputs table as it is, then stops because it lacks the file-table
  ## columns: "output table must have columns named file, fun, package, objectName, ..."
  base <- withr::local_tempdir()
  expect_no_error(run_simspades(
    modules = character(),
    times = list(start = 0, end = 1),
    paths = list(modulePath = base, inputPath = base, cachePath = base),
    out_dir = file.path(base, "out"),
    outputs = outputs_spec()
  ))
})
