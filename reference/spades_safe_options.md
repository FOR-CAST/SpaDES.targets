# Safe 'SpaDES'/'reproducible' options for targets-orchestrated runs

Returns the set of options that make `targets` the sole orchestrator and
cache and disable the known-destructive / non-headless-safe
PredictiveEcology behaviours. In particular it:

## Usage

``` r
spades_safe_options(strict = FALSE)
```

## Arguments

- strict:

  If `TRUE`, turn the development diagnostics back **on**
  (`spades.debug`, `spades.moduleCodeChecks`, `spades.testMemoryLeaks`,
  `spades.keepCompleted`), which the production default (`FALSE`) leaves
  off for speed/memory. Use during development to validate modules.

## Value

A named `list` of options suitable for
[`base::options()`](https://rdrr.io/r/base/options.html) or
[`withr::with_options()`](https://withr.r-lib.org/reference/with_options.html).

## Details

- makes caching a pass-through so `targets` is the only cache
  (`reproducible.useCache = FALSE`, etc.);

- keeps a `simList` from being serialized to disk on exit
  (`spades.saveSimOnExit = FALSE`) – this package never serializes a
  `simList`;

- keeps spatial reads on the `terra` path (`reproducible.rasterRead`,
  `reproducible.shapefileRead`);

- guards against a non-interactive worker hanging on
  [`browser()`](https://rdrr.io/r/base/browser.html)
  (`spades.browserOnError = FALSE`) or on a blocking download prompt
  (`reproducible.interactiveOnDownloadFail = FALSE`);

- keeps `SpaDES.tools`' `spread()` and `spread2()` on their R
  implementation (`spades.useSpreadCpp = FALSE`). Their C++ path returns
  every cell as `"inactive"`, so a spread a module resumes from its
  `"activeSource"` cells, as scfm's fire spread does, would stop without
  an error.

- keeps `simInit()` from building `studyArea` from `studyAreaReporting`
  (`spades.studyAreaFromReporting = FALSE`; read by SpaDES.core
  3.3.0.9003 and later). Otherwise, once a module declares
  `.studyAreaExpectsBuffer`, a stage given `studyAreaReporting` without
  `studyArea` gets a `studyArea` buffered by the largest declared width,
  clipped to the modules' `spatialExtent` and dissolved to one feature;
  with the option off, `studyArea` is left to the caller or the stage's
  modules. A stage that is given `studyArea` is not affected either way,
  and SpaDES.core's check that a given `studyArea` covers
  `studyAreaReporting` plus the buffer stays on
  (`spades.verboseStudyArea = 0` turns it off).

- sends downloads under an honest user agent (`reproducible.useragent`):
  the caller's own, if they set one, otherwise
  `"R/<version> reproducible (+https://github.com/PredictiveEcology/reproducible)"`.
  forestInputs' `withBrowserUserAgent()`, which LandR's NRCan readers
  also use, swaps in a web browser's user agent only when the option is
  unset or reproducible's default, so it leaves this one alone. NRCan's
  newer download host refuses a `.tif` or `.zip` request without a
  browser's user agent (HTTP 403), so such a download fails, unless the
  code that asked for it catches the error (forestInputs takes a failed
  download of CanLaD's next-year file to mean it is not published yet);
  files already on disk are still read. With `launcher = "callr"`,
  `objects` is evaluated before these options are set, and the caller's
  own user agent counts only if it is set in the subprocess (its
  `.Rprofile`) or passed in `.options`.

This is the single place that encodes the option "firewall" – the one
adapter that absorbs upstream option renames/removals (e.g. the
dev-version renames `spades.allowSequentialCaching` -\>
`spades.cacheChaining` and `reproducible.useTerra` -\>
`reproducible.rasterRead`, both handled here). Audited against
`SpaDES.core` 3.3.0.9003 / `reproducible` 3.2.1.9073 / `SpaDES.tools`
2.1.3.9014 (`reproducible.useragent` against `reproducible` 3.3.0.9002);
audit it again on each dev bump.

Not set here (left to the caller / per run): `reproducible.leaveOnDisk`
(keep its `TRUE` default, but pin terra scratch + `memfrac` and always
[`write_spatial()`](https://github.com/FOR-CAST/SpaDES.targets/reference/write_spatial.md)
before a process/target boundary so file-backed rasters stay valid), and
the Google Drive download knobs (`reproducible.gdriveNoAuth` /
`reproducible.useGdown`), which are per-project and asset-specific.

## Examples

``` r
str(spades_safe_options())
#> List of 24
#>  $ Require.install                       : logi FALSE
#>  $ spades.useRequire                     : logi FALSE
#>  $ spades.cacheChaining                  : logi FALSE
#>  $ spades.allowSequentialCaching         : logi FALSE
#>  $ reproducible.useCache                 : logi FALSE
#>  $ reproducible.useMemoise               : logi FALSE
#>  $ reproducible.useCloud                 : logi FALSE
#>  $ spades.allowInitDuringSimInit         : logi FALSE
#>  $ spades.futureEvents                   : logi FALSE
#>  $ spades.recoveryMode                   : logi FALSE
#>  $ spades.saveSimOnExit                  : logi FALSE
#>  $ spades.browserOnError                 : logi FALSE
#>  $ reproducible.interactiveOnDownloadFail: logi FALSE
#>  $ reproducible.objSize                  : logi FALSE
#>  $ spades.useSpreadCpp                   : logi FALSE
#>  $ spades.studyAreaFromReporting         : logi FALSE
#>  $ reproducible.useragent                : chr "R/4.6.2 reproducible (+https://github.com/PredictiveEcology/reproducible)"
#>  $ reproducible.useTerra                 : logi TRUE
#>  $ reproducible.rasterRead               : chr "terra::rast"
#>  $ reproducible.shapefileRead            : chr "terra::vect"
#>  $ spades.debug                          : logi FALSE
#>  $ spades.moduleCodeChecks               : logi FALSE
#>  $ spades.testMemoryLeaks                : logi FALSE
#>  $ spades.keepCompleted                  : logi FALSE
str(spades_safe_options(strict = TRUE))
#> List of 24
#>  $ Require.install                       : logi FALSE
#>  $ spades.useRequire                     : logi FALSE
#>  $ spades.cacheChaining                  : logi FALSE
#>  $ spades.allowSequentialCaching         : logi FALSE
#>  $ reproducible.useCache                 : logi FALSE
#>  $ reproducible.useMemoise               : logi FALSE
#>  $ reproducible.useCloud                 : logi FALSE
#>  $ spades.allowInitDuringSimInit         : logi FALSE
#>  $ spades.futureEvents                   : logi FALSE
#>  $ spades.recoveryMode                   : logi FALSE
#>  $ spades.saveSimOnExit                  : logi FALSE
#>  $ spades.browserOnError                 : logi FALSE
#>  $ reproducible.interactiveOnDownloadFail: logi FALSE
#>  $ reproducible.objSize                  : logi FALSE
#>  $ spades.useSpreadCpp                   : logi FALSE
#>  $ spades.studyAreaFromReporting         : logi FALSE
#>  $ reproducible.useragent                : chr "R/4.6.2 reproducible (+https://github.com/PredictiveEcology/reproducible)"
#>  $ reproducible.useTerra                 : logi TRUE
#>  $ reproducible.rasterRead               : chr "terra::rast"
#>  $ reproducible.shapefileRead            : chr "terra::vect"
#>  $ spades.debug                          : logi TRUE
#>  $ spades.moduleCodeChecks               : logi TRUE
#>  $ spades.testMemoryLeaks                : logi TRUE
#>  $ spades.keepCompleted                  : logi TRUE
```
