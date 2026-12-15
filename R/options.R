#' Safe 'SpaDES'/'reproducible' options for targets-orchestrated runs
#'
#' Returns the set of options that make `targets` the sole orchestrator and
#' cache and disable the known-destructive / non-headless-safe PredictiveEcology
#' behaviours. In particular it:
#'
#' * makes caching a pass-through so `targets` is the only cache
#'   (`reproducible.useCache = FALSE`, etc.);
#' * keeps a `simList` from being serialized to disk on exit
#'   (`spades.saveSimOnExit = FALSE`) -- this package never serializes a `simList`;
#' * keeps spatial reads on the `terra` path (`reproducible.rasterRead`,
#'   `reproducible.shapefileRead`);
#' * guards against a non-interactive worker hanging on `browser()`
#'   (`spades.browserOnError = FALSE`) or on a blocking download prompt
#'   (`reproducible.interactiveOnDownloadFail = FALSE`);
#' * keeps `SpaDES.tools`' `spread()` and `spread2()` on their R implementation
#'   (`spades.useSpreadCpp = FALSE`). Their C++ path returns every cell as
#'   `"inactive"`, so a spread a module resumes from its `"activeSource"` cells,
#'   as scfm's fire spread does, would stop without an error.
#' * keeps `simInit()` from building `studyArea` from `studyAreaReporting`
#'   (`spades.studyAreaFromReporting = FALSE`; read by SpaDES.core 3.3.0.9003
#'   and later). Otherwise, once a module declares `.studyAreaExpectsBuffer`, a
#'   stage given `studyAreaReporting` without `studyArea` gets a `studyArea`
#'   buffered by the largest declared width, clipped to the modules'
#'   `spatialExtent` and dissolved to one feature; with the option off,
#'   `studyArea` is left to the caller or the stage's modules. A stage that is
#'   given `studyArea` is not affected either way, and
#'   SpaDES.core's check that a given `studyArea` covers `studyAreaReporting`
#'   plus the buffer stays on (`spades.verboseStudyArea = 0` turns it off).
#' * sends downloads under an honest user agent (`reproducible.useragent`): the
#'   caller's own, if they set one, otherwise
#'   `"R/<version> reproducible (+https://github.com/PredictiveEcology/reproducible)"`.
#'   forestInputs' `withBrowserUserAgent()`, which LandR's NRCan readers also
#'   use, swaps in a web browser's user agent only when the option is unset or
#'   reproducible's default, so it leaves this one alone. NRCan's newer download
#'   host refuses a `.tif` or `.zip` request without a browser's user agent (HTTP
#'   403), so such a download fails, unless the code that asked for it catches
#'   the error (forestInputs takes a failed download of CanLaD's next-year file
#'   to mean it is not published yet); files already on disk are still read.
#'   With `launcher = "callr"`, `objects` is evaluated before these options are
#'   set, and the caller's own user agent counts only if it is set in the
#'   subprocess (its `.Rprofile`) or passed in `.options`.
#'
#' This is the single place that encodes the option "firewall" -- the one
#' adapter that absorbs upstream option renames/removals (e.g. the dev-version
#' renames `spades.allowSequentialCaching` -> `spades.cacheChaining` and
#' `reproducible.useTerra` -> `reproducible.rasterRead`, both handled here).
#' Audited against `SpaDES.core` 3.3.0.9003 / `reproducible` 3.2.1.9073 /
#' `SpaDES.tools` 2.1.3.9014 (`reproducible.useragent` against `reproducible`
#' 3.3.0.9002); audit it again on each dev bump.
#'
#' Not set here (left to the caller / per run): `reproducible.leaveOnDisk`
#' (keep its `TRUE` default, but pin terra scratch + `memfrac` and always
#' [write_spatial()] before a process/target boundary so file-backed rasters
#' stay valid), and the Google Drive download knobs
#' (`reproducible.gdriveNoAuth` / `reproducible.useGdown`), which are
#' per-project and asset-specific.
#'
#' @param strict If `TRUE`, turn the development diagnostics back **on**
#'   (`spades.debug`, `spades.moduleCodeChecks`, `spades.testMemoryLeaks`,
#'   `spades.keepCompleted`), which the production default (`FALSE`) leaves off
#'   for speed/memory. Use during development to validate modules.
#' @return A named `list` of options suitable for [base::options()] or
#'   [withr::with_options()].
#' @export
#' @examples
#' str(spades_safe_options())
#' str(spades_safe_options(strict = TRUE))
spades_safe_options <- function(strict = FALSE) {
  diag <- isTRUE(strict) # dev diagnostics: off in production, on under strict
  list(
    ## package management -- renv is the installer, not Require
    Require.install = FALSE,
    spades.useRequire = FALSE,
    ## caching -- targets is the sole cache
    spades.cacheChaining = FALSE,
    spades.allowSequentialCaching = FALSE, # removed-in-dev alias; set for cross-version safety
    reproducible.useCache = FALSE,
    reproducible.useMemoise = FALSE,
    reproducible.useCloud = FALSE,
    ## destructive behaviours / non-headless-safe guards
    spades.allowInitDuringSimInit = FALSE,
    spades.futureEvents = FALSE,
    spades.recoveryMode = FALSE, # dev default 1 (ON)
    spades.saveSimOnExit = FALSE, # dev default TRUE -> never serialize the simList
    spades.browserOnError = FALSE, # guard vs worker hang on error
    reproducible.interactiveOnDownloadFail = FALSE, # guard vs stdin block on download fail
    reproducible.objSize = FALSE,
    ## simulation -- spread()/spread2() stay on the R implementation: the C++ path returns every
    ## cell "inactive", so a spread resumed from "activeSource" cells (scfm) would stop silently
    spades.useSpreadCpp = FALSE,
    ## study area -- studyArea is the caller's or the modules' to make; simInit() never builds
    ## it from studyAreaReporting (SpaDES.core >= 3.3.0.9003 reads this; earlier versions ignore it)
    spades.studyAreaFromReporting = FALSE,
    ## downloads -- never under a browser's name: forestInputs replaces only reproducible's default
    reproducible.useragent = .honest_useragent(),
    ## spatial -- terra-first. useTerra was renamed to rasterRead in dev; set both
    ## for cross-version safety (consumers pin different reproducible dev SHAs).
    reproducible.useTerra = TRUE,
    reproducible.rasterRead = "terra::rast",
    reproducible.shapefileRead = "terra::vect", # override dev default "sf::st_read"
    ## development diagnostics -- off for production, on under strict = TRUE
    spades.debug = diag,
    spades.moduleCodeChecks = diag,
    spades.testMemoryLeaks = diag,
    spades.keepCompleted = diag
  )
}

#' Evaluate code with the safe SpaDES options set
#'
#' Temporarily sets [spades_safe_options()] (optionally merged with `.options`)
#' for the duration of `code`, restoring the previous options afterwards.
#' Require, reproducible, SpaDES.tools and SpaDES.core, where installed, are
#' loaded first, so the defaults they set for these options when they load are
#' what is restored. So is the installed package each `.options` name belongs
#' to: the longest part of the name before a dot that names one (`LandR` for
#' `LandR.verbose`, `crew.ssh` for `crew.ssh.nodes`). A package that first
#' loaded during `code` would otherwise leave those options unset afterwards,
#' for whatever runs next in the process. An option named otherwise (e.g.
#' `datatable.verbose`, set by data.table) is not covered. These packages load
#' before `.options` is set, so a package that reads its own option while it
#' loads sees the value from outside the run, not the one in `.options`.
#'
#' @param code Code to evaluate.
#' @param .options A named `list` of extra options to merge over (and override)
#'   [spades_safe_options()].
#' @inheritParams spades_safe_options
#' @return The value of `code`, invisibly if `code` is invisible.
#' @export
#' @examples
#' with_spades_safe_options(getOption("reproducible.useCache"))
with_spades_safe_options <- function(code, .options = list(), strict = FALSE) {
  ## loaded before withr takes its snapshot: a package that first loads inside `code` keeps the values
  ## set here (it sets only unset options), and withr would then remove them on exit
  for (pkg in c(.firewall_packages, .option_packages(names(.options)))) {
    requireNamespace(pkg, quietly = TRUE)
  }
  opts <- utils::modifyList(spades_safe_options(strict = strict), .options)
  withr::with_options(opts, code)
}

## The packages whose options spades_safe_options() sets
.firewall_packages <- c("Require", "reproducible", "SpaDES.tools", "SpaDES.core")

## The installed package each option name belongs to: the longest part of the name before a dot
## that names an installed package (`crew.ssh` for `crew.ssh.nodes`); none for a name like `.foo`
.option_packages <- function(optionNames) {
  pkgs <- vapply(
    as.character(optionNames),
    function(nm) {
      parts <- strsplit(nm, ".", fixed = TRUE)[[1L]]
      for (k in rev(seq_len(max(length(parts) - 1L, 0L)))) {
        p <- paste(parts[seq_len(k)], collapse = ".")
        if (nzchar(p) && nzchar(system.file(package = p))) {
          return(p)
        }
      }
      NA_character_
    },
    character(1),
    USE.NAMES = FALSE
  )
  unique(pkgs[!is.na(pkgs)])
}

## The caller's user agent for downloads if they set one (one non-empty string); otherwise an honest
## one. Never NULL or reproducible's default, which forestInputs' withBrowserUserAgent() replaces
## with a browser's.
.honest_useragent <- function() {
  ua <- getOption("reproducible.useragent")
  if (
    !is.character(ua) ||
      length(ua) != 1L ||
      is.na(ua) ||
      !nzchar(ua) ||
      identical(ua, "https://github.com/PredictiveEcology/reproducible")
  ) {
    ua <- paste0(
      "R/",
      getRversion(),
      " reproducible (+https://github.com/PredictiveEcology/reproducible)"
    )
  }
  ua
}
