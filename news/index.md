# Changelog

## SpaDES.targets (development version)

- [`with_spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/with_spades_safe_options.md),
  and so `run_simspades(.options = )`, also loads, before it sets the
  options, the installed package each `.options` name belongs to: the
  longest part of the name before a dot that names one (`LandR` for
  `LandR.verbose`, `crew.ssh` for `crew.ssh.nodes`). Such a package that
  first loaded during the run kept the value given in `.options`, and
  withr then removed it when the run ended, leaving the option unset for
  whatever ran next in the process instead of at the package’s default.
  An option named otherwise (e.g. `datatable.verbose`) is not covered.
  Because these packages now load before `.options` is set, a package
  that reads its own option while it loads (e.g. rgl’s `rgl.useNULL`)
  sees the value from outside the run, not the one in `.options`; set
  such an option before the run instead. Stage commands do not change,
  so no targets re-run (0.0.0.9046).

- [`with_spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/with_spades_safe_options.md)
  loads Require, reproducible, SpaDES.tools and SpaDES.core (those
  installed) before it sets the safe options. A package that first
  loaded inside it kept the values set there, since a package sets only
  options that are not set yet, and withr removed them when it returned,
  leaving them unset for whatever ran next in the process.
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  already loaded SpaDES.core, and with it reproducible and Require,
  before that point, so in a stage this affected only SpaDES.tools’
  `spades.useSpreadCpp`, when a module first loaded SpaDES.tools, and
  SpaDES.tools reads that option with
  [`isTRUE()`](https://rdrr.io/r/base/Logic.html), so unset behaved as
  its default `FALSE`. Stage commands do not change, so no targets
  re-run (0.0.0.9045).

- [`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md)
  sets `reproducible.useragent` to the caller’s own user agent if they
  set one, otherwise to
  `"R/<version> reproducible (+https://github.com/PredictiveEcology/reproducible)"`,
  so a stage’s downloads are not sent under a web browser’s name unless
  the caller chooses one. forestInputs’ `withBrowserUserAgent()`
  (PredictiveEcology/forestInputs#9), which LandR’s NRCan readers use
  since PredictiveEcology/LandR#306, swaps in a browser’s user agent
  only when the option is unset or reproducible’s default. NRCan’s newer
  download host refuses a `.tif` or `.zip` request without a browser’s
  user agent (HTTP 403), so such a download now fails, unless the code
  that asked for it catches the error (forestInputs takes a failed
  download of CanLaD’s next-year file to mean it is not published yet);
  files already on disk are still read. With `launcher = "callr"`,
  `objects` is evaluated before the safe options are set. Stage commands
  do not change, so no targets re-run (0.0.0.9045).

- [`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md)
  sets `spades.studyAreaFromReporting = FALSE`, so `simInit()` in a
  stage never builds `studyArea` from `studyAreaReporting`. From
  SpaDES.core 3.3.0.9003 (PredictiveEcology/SpaDES.core#551), once a
  module declares `.studyAreaExpectsBuffer`, a stage given
  `studyAreaReporting` without `studyArea` would otherwise get a
  `studyArea` buffered by the largest declared width, clipped to the
  modules’ `spatialExtent` and dissolved to one feature; with the option
  off, `studyArea` is left to the caller or the stage’s modules, as
  before. Stages given `studyArea` are not affected, SpaDES.core’s check
  that a given `studyArea` covers `studyAreaReporting` plus the buffer
  stays on, and earlier SpaDES.core versions ignore the option. Stage
  commands do not change, so no targets re-run (0.0.0.9044).

- The terra memory cap
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  sets for `mem_workers` (`mem_frac` x RAM / `mem_workers`) now only
  lowers terra’s `memmax`, never raises it. In one pipeline, a
  simulation stage’s 15 workers each got 32.5 GB on a 976 GB node, twice
  terra’s 16 GB default.
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  also lowers GDAL’s block cache, which GDAL sizes at 5% of RAM in each
  process (25-50 GB on 0.5-1 TB nodes), to 512 MB, or to new
  `gdal_cache_mb` (default
  `getOption("SpaDES.targets.gdal_cache_mb", 512)`, read when the stage
  runs); a smaller cache is kept. A crop of a GeoTIFF stored one full
  row per block kept every row it read in that cache: cropping the
  SCANFI land cover to one study area peaked at 18.4 GB, against 2.9 GB
  with a 512 MB cache, with the same values and in less time. Both
  settings, and terra’s temporary-file directory, are now put back to
  the values they had when the run ends; before, a crew worker kept one
  stage’s `memmax` for every stage it ran next, and a run with
  `paths$scratchPath` set reset terra’s temporary-file directory to R’s
  [`tempdir()`](https://rdrr.io/r/base/tempfile.html), dropping one the
  worker had set. Stage commands do not change, so no targets re-run:
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  puts `gdal_cache_mb` into the command only when it is given
  (0.0.0.9043).

- [`sim_objects()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_objects.md)
  and
  [`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)
  skip figures saved with ragg’s file devices (`agg_png`, `agg_jpeg`,
  `agg_tiff`, `agg_ppm`, `agg_webp`, `agg_webp_anim`,
  `agg_supertransparent`), as they skip those saved with `ggsave()` or a
  grDevices device. SpaDES.core’s `Plots()` now saves png, jpeg and tiff
  figures with ragg when it is installed and records
  [`ragg::agg_png`](https://ragg.r-lib.org/reference/agg_png.html) as
  the saving function, which was not recognised as a figure, so a figure
  saved under an object’s name could be picked as that object’s latest
  save. Stage commands do not change, so no targets re-run (0.0.0.9042).

- The memory cap
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  sets for terra (`mem_workers`) now takes the memory limit of the
  worker’s own cgroup and of every cgroup above it, not only the root’s.
  A container’s limit is at the root, but a scheduler such as SLURM sets
  a job’s limit on the job’s own cgroup, below the root, so inside a
  SLURM job the cap was sized to the whole node: 755 GB in a job limited
  to 8 GB, so terra could plan to use many times what the job may. Under
  SLURM, `mem_workers` counts the workers in one job, not on the node.
  Stage commands do not change, so no targets re-run (0.0.0.9041).

- [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md),
  and so `tar_simspades(fingerprint = TRUE)`, no longer stops when none
  of a stage’s modules declares a package in `reqdPkgs`; the fingerprint
  then holds the modules’ entries alone. It stopped with “‘names’
  attribute \[1\] must be the same length as the vector \[0\]”. Commands
  of stages whose modules declare packages do not change, so their
  targets do not re-run (0.0.0.9040).

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  no longer passes an empty `outputs` table to `simInitAndSpades()`. A
  stage given `outputs = outputs_spec()` with no objects, i.e. one that
  saves nothing, stopped in `simInit()` with “output table must have
  columns named file, fun, package, objectName, saveTime, saved,
  arguments”: SpaDES.core keeps an empty table as it is, without the
  columns it then checks for. Commands of stages that save something do
  not change, so their targets do not re-run (0.0.0.9038).

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  and
  [`write_spatial()`](https://github.com/FOR-CAST/SpaDES.targets/reference/write_spatial.md)
  fix GDAL’s write time in GeoPackages (`OGR_CURRENT_DATE`, set to
  2000-01-01 unless already set), only while they run. GDAL stamped the
  time of writing into `gpkg_contents`, so the same layer written twice
  gave two different files, and a stage that re-ran on unchanged data
  outdated every stage downstream of its `*_files` target. In one
  pipeline, a re-run of the preamble or data preparation re-ran about 23
  hours of downstream stages. Stage commands do not change; files
  written before this carry their old dates, so each stage’s next run
  writes different bytes once (0.0.0.9037).

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  passes its arguments to `simInitAndSpades()` by name, not by value,
  and so does a `launcher = "callr"` subprocess to
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md).
  [`do.call()`](https://rdrr.io/r/base/do.call.html) wrote every value,
  the stage’s `objects` included, into the call stack for the whole run.
  parallelly stores
  [`sys.calls()`](https://rdrr.io/r/base/sys.parent.html) on each
  cluster node, and future names a new cluster by serializing it, so a
  module that started a
  [`future::multisession`](https://future.futureverse.org/reference/multisession.html)
  plan serialized the stage’s inputs once per worker. In one pipeline,
  the NRV summary of the study area with the largest reporting polygons
  (211 MiB) failed after 18 hours, when it started 8 plot workers, with
  “long vectors not supported yet” from
  [`tools::md5sum()`](https://rdrr.io/r/tools/md5sum.html). Stage
  commands do not change, so no targets re-run (0.0.0.9036).

- `outputs_spec(qs = )` is renamed `outputs_spec(qs2 = )` and names its
  files `<objectName>.qs2`. The files are written by
  [`qs2::qs_save()`](https://rdrr.io/pkg/qs2/man/qs_save.html), while
  `.qs` is the extension of the deprecated qs package’s format. A call
  that still passes `qs =` now stops with “unused argument”
  (0.0.0.9035).

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  and
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  can run a stage in an R subprocess: `launcher = "callr"`, with
  `renv_profile` naming the renv profile it activates first. Then
  SpaDES.core and the modules’ packages need to be installed only in
  that profile, not in the pipeline’s library; only SpaDES.targets is
  needed in both. The arguments go to the subprocess through a file and
  only the manifest comes back. A `SpatRaster` in `objects` whose values
  are in a file crosses as a reference to the file, so the subprocess
  reads it from disk as the calling process would. New `setup` runs a
  function in the process that runs the simulation, before `simInit()`,
  for state that cannot be passed as an object, such as logging in to a
  service the modules download from.
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  also takes a quoted expression as `fingerprint`
  (e.g. `quote(stage_code)`, naming a target), refuses
  `fingerprint = TRUE` beside `renv_profile` because it would read
  package versions from the wrong library, and passes `...` to the
  primary target (e.g. `resources`). Stages that use none of these keep
  the same command, so no targets re-run (0.0.0.9034).

- `outputs_spec(qs = , csv = )` now saves. SpaDES.core has no file
  extension for
  [`data.table::fwrite()`](https://rdrr.io/pkg/data.table/man/fwrite.html),
  so any `csv` object stopped `simInit()` with “no file extension”, and
  it named [`qs2::qs_save()`](https://rdrr.io/pkg/qs2/man/qs_save.html)
  files `.qs2`, not the documented `.qs`. Both groups now name their
  files `<objectName>.qs` and `<objectName>.csv`, as vectors are named
  `.gpkg`; SpaDES.core still adds the time (`species_year1.csv`).
  Neither group had been run against SpaDES.core before. New
  `outputs_spec(arguments = )` passes per-object arguments to the save
  function, e.g. `list(pixelGroupMap = list(datatype = "INT4U"))` to
  keep a raster of integer codes from being written as floating point
  (0.0.0.9033).

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  sets `.useCache = FALSE` for every module of the stage that does not
  set `.useCache` itself. The safe options switch reproducible’s cache
  off, but SpaDES.core decides whether an event is cached from the
  module’s own `.useCache`, and a default that names events
  (e.g. `c(".inputObjects", "init")`) makes `simInit()` stop with
  “argument is of length zero” on SpaDES.core 3.2.1.9040 and later
  (PredictiveEcology/SpaDES.core#506). In one pipeline, this stopped the
  growth-curve stage; its `.inputObjects` had also taken 12.5 minutes
  through the cache-chaining setup, against 8 seconds with caching off.
  A value the caller sets is kept. Only stages run through
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  or
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  are covered: a direct `simInit()` or `simInitAndSpades()` call, and a
  `simInit()` a module runs nested inside it, still need their own
  `.useCache = FALSE` (or `NULL`, which also counts as off). Stage
  commands do not change, so no targets re-run (0.0.0.9032).

- SpaDES.targets requires workflowtools (\>= 0.0.21), the first version
  with `project_relative_path()`. With an older workflowtools installed,
  it loaded without complaint and then every
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  stage failed after its simulation, in `normalize_outputs()`.

- [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md)
  maps a saved file back through the project’s own symlinks, with
  workflowtools’ `project_relative_path()`. The copy it carried kept the
  path after the deepest folder name the file’s path shared with the
  project’s, so an `outputs` symlink whose target did not contain the
  project’s name gave a path that did not resolve (e.g. `proj-out/...`
  for an `outputs` link to a sibling `proj-out`). SpaDES.targets now
  imports workflowtools.

- [`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md)
  sets `spades.useSpreadCpp = FALSE`, so `SpaDES.tools`’ `spread()` and
  `spread2()` stay on their R implementation. `SpaDES.tools` 2.1.3.9014
  added the option (off by default) to hand those calls to
  `spreadCpp()`, whose result marks every cell `"inactive"`; scfm’s fire
  spread resumes from the `"activeSource"` cells its escape step
  returns, so with the option on, escaped fires would stop spreading
  without an error. Stage commands do not change, so no targets re-run
  (0.0.0.9029).

- `outputs_spec(vect = )` and
  [`write_spatial()`](https://github.com/FOR-CAST/SpaDES.targets/reference/write_spatial.md)
  name a GeoPackage’s key column `fid_gpkg` instead of GDAL’s default
  `fid`. With the key column named `fid`, GDAL refuses a non-integer
  field named `FID` (in any case), so saving such a vector stopped with
  “Field creation failed for: FID”; an integer `FID` field was taken as
  the key, dropped from the fields, and failed on repeated values. A
  shapefile written with no fields carries a dummy `FID` field that
  terra reads back as numeric. In one pipeline, the data-preparation
  stage reads the study area from the preamble’s earlier shapefile
  output, and would have stopped when saving it as a GeoPackage. A field
  named `FID` is now kept as it was (0.0.0.9028).

- [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  gains `fingerprint_modules`, and
  [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md)
  `extra_modules`: modules whose code a stage depends on without running
  them itself, such as a module that one of the stage’s modules runs
  nested inside it. With `fingerprint = TRUE`, their code and the
  packages in their `reqdPkgs` join the stage’s fingerprint. In one
  pipeline, the `Biomass_speciesFactorial` and `Biomass_borealDataPrep`
  stages each run `Biomass_core` internally, so a change to
  `Biomass_core` alone left both stages up to date with results from the
  old code. Each module named this way must be found in the module path,
  so a misspelt name stops the pipeline from being defined rather than
  never changing. Stages that do not use the argument keep the same
  command (0.0.0.9027).

- [`sim_objects()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_objects.md)
  and
  [`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)
  skip figures.
  [`SpaDES.core::Plots()`](https://spades-core.predictiveecology.org/reference/Plots.html)
  registers each image it saves as an output named after the file, often
  the plotted object’s name, so a figure saved after the data was taken
  as that object’s latest save: scfmDataPrep’s `flammableMap.png`
  replaced `flammableMap.tif`, and
  [`sim_objects()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_objects.md)
  stopped with “No reader is known for save function ggsave”. Rows saved
  by
  [`ggplot2::ggsave()`](https://ggplot2.tidyverse.org/reference/ggsave.html)
  or a graphics device are now left out (0.0.0.9026).

- `outputs_spec(vect = )` now saves vectors as GeoPackage (`.gpkg`), as
  documented. It left the file name to SpaDES.core, which saves a
  `writeVector()` output as a shapefile: field names longer than 10
  characters were cut (scfm’s `maxBurnCells` came back as `maxBurnCel`),
  and the stage’s file list held the `.shp` but not the `.dbf`, `.shx`
  and `.prj` files beside it. The returned table gains a `file` column,
  `NA` except for vectors (0.0.0.9025).

- [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md)
  packs the terra objects in a stage’s `plain` objects with the new
  [`pack_terra()`](https://github.com/FOR-CAST/SpaDES.targets/reference/pack_terra.md),
  and
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  unpacks its `objects` with
  [`unpack_terra()`](https://github.com/FOR-CAST/SpaDES.targets/reference/pack_terra.md).
  A `SpatRaster` or `SpatVector` holds a pointer that does not survive
  [`saveRDS()`](https://rdrr.io/r/base/readRDS.html), which is how
  `targets` stores a stage’s value, so a terra object passed to the next
  stage as a `plain` object (for example a list of disturbance layers)
  failed there with “external pointer is not valid”. Read such objects
  from a target with `unpack_terra(tar_read(...))`. Only plain
  (unclassed) lists are walked, so data frames, dates and fitted models
  pass through unchanged; a `SpatRaster` is packed by value, and
  [`pack_terra()`](https://github.com/FOR-CAST/SpaDES.targets/reference/pack_terra.md)
  stops if terra could only store a path to its file (0.0.0.9024).

- [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md),
  and so `tar_simspades(fingerprint = TRUE)`, accepts several module
  paths, as SpaDES.core does: each module is taken from the first
  `modulePath` entry that has its `<module>.R`. A stage whose
  `paths$modulePath` had more than one entry, such as
  `c("modules", "modules/scfm/modules")` for child modules kept inside a
  parent module’s repository, failed with “the condition has length \>
  1” when the pipeline was defined. Fingerprints for a single module
  path are unchanged (0.0.0.9023).

- [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md)
  now identifies a module that is its own git checkout by the content of
  its tracked files, leaving out documentation, instead of by its
  commit. Any commit changed the commit, so a CI job that only rebuilt a
  module’s `.Rmd` manual re-ran every stage using that module. In one
  pipeline, one such commit to the data-preparation module would have
  re-run the whole pipeline. Files under `figures/`, `tests/`, `docs/`
  and `.github/`, `.Rmd`/`.md`/`.qmd`/`.html`/`.bib`/`.tex`/`.css` and
  image files, and a few repository config files are now left out; every
  other tracked file still counts, including data tables a module reads.
  Because the working-tree content is hashed, uncommitted code edits
  still count, and a manual rendered locally no longer does. Modules
  that are not their own checkout are hashed as before. Pipelines using
  `fingerprint = TRUE` see every stage’s command change once
  (0.0.0.9022).

- `stage_fingerprint(packages = "remote")` (the default, and what
  `tar_simspades(fingerprint = TRUE)` uses) now really includes only
  remote-installed packages. A package counted as remote whenever it had
  a `RemoteSha`, but pak, including renv’s pak backend, records
  repository installs with a `RemoteSha` too, set to the version
  (`RemoteType: standard`). So every CRAN or Posit Package Manager
  package in a module’s `reqdPkgs` was fingerprinted as
  `Version@Version`, and a routine CRAN upgrade re-ran every stage using
  it. Repository installs are now recognised by `RemoteType` or by a
  `RemoteSha` equal to the version; GitHub and r-universe installs,
  which record a git commit, are unaffected. Pipelines that enabled
  fingerprinting see each affected stage’s command change once.

- new
  [`stage_fingerprint()`](https://github.com/FOR-CAST/SpaDES.targets/reference/stage_fingerprint.md),
  and a `fingerprint` argument to
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  (off by default; `options(SpaDES.targets.fingerprint = TRUE)` enables
  it pipeline-wide). A stage’s command names its modules only as
  strings, alongside `params` and `paths`, so editing a module or
  upgrading a package it uses never invalidated the stage, and a re-run
  silently reused outputs built by the old code. With
  `fingerprint = TRUE` the command carries each module’s git commit
  (plus a hash of any uncommitted diff), or a hash of its `.R` files
  when the module is not its own checkout, and the `Version@RemoteSha`
  of every remote-installed package in the modules’ `reqdPkgs`
  (`options(SpaDES.targets.fingerprint_packages = "all")` adds
  repository packages by version). Package names come from parsing each
  module’s `reqdPkgs`, so file-path parameter defaults and other
  `a/b`-shaped metadata are never mistaken for packages. Opt-in because
  enabling it changes every stage’s command once, invalidating all
  existing stages on the next run.
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  gains a matching `fingerprint` argument, which the run itself ignores.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  now resolves `log_file` (and its `*_warnings.txt` / `*_traceback.txt`
  siblings) to an **absolute** path. These files are written from
  [`withCallingHandlers()`](https://rdrr.io/r/base/conditions.html)
  handlers, which fire at the signal site – wherever the run happens to
  be standing, not where it started.
  [`archive::archive_extract()`](https://archive.r-lib.org/reference/archive_extract.html)
  [`setwd()`](https://rdrr.io/r/base/getwd.html)s to its destination for
  the duration of an extraction (so does any `prepInputs()` that unpacks
  an archive) and drives a cli progress bar that signals a `message`
  from inside that window; with a project-relative `log_file` the
  handler’s [`cat()`](https://rdrr.io/r/base/cat.html) then resolved
  under the *extraction* directory and failed with “cannot open the
  connection”. Because that error is raised inside a calling handler,
  which truncates the handler stack, it also took out the caller’s own
  [`tryCatch()`](https://rdrr.io/r/base/conditions.html) – in one
  pipeline killing an extraction mid-write, leaving a 1.88 GB shapefile
  truncated, while the traceback write failed identically and hid the
  cause. Resolving once, at the single point where the three paths are
  constructed, makes the run logger immune to any callee’s working
  directory;

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  and
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  gain a `log_file` argument that restores per-run SpaDES logging (as
  the pre-`targets` orchestration did via `outputs/<run>/log/`). When
  set, the run is invoked with a **scalar** `debug = 1` (which makes
  SpaDES emit the per-event trace + informational output as messages)
  and every message is captured to `log_file`. A scalar `debug` is
  deliberate: it dodges the debug-as-list crashes in current SpaDES.core
  – `debugToVerbose()` returning a per-element vector into
  `setPaths(silent = verbose <= 0)` (PredictiveEcology/SpaDES.core#322),
  and an unguarded `ifelse(debug < 1, ...)` in the event loop – both of
  which error “‘list’ object cannot be coerced”/“condition has length \>
  1” when `debug` is a list. Capturing messages ourselves also puts the
  trace in the file regardless of SpaDES.core’s own (currently broken)
  file-appender routing. (0.0.0.9016/.9017 briefly used a `debug`-list
  form, which crashed stages with events; 0.0.0.9018 switched to the
  scalar-`debug` + message-capture approach.) Because base
  [`warnings()`](https://rdrr.io/r/base/warnings.html)/[`traceback()`](https://rdrr.io/r/base/traceback.html)
  are unreliable here –
  [`warnings()`](https://rdrr.io/r/base/warnings.html) depends on
  `options(warn)`, caps at 50, and (like
  [`traceback()`](https://rdrr.io/r/base/traceback.html)) misses
  `rlang`/`cli` classed conditions – every warning is instead captured
  *as it is signalled* via a calling handler (unmuffled, so it still
  reaches the SpaDES log/console) to a sibling `*_warnings.txt`, and an
  [`rlang::trace_back()`](https://rlang.r-lib.org/reference/trace_back.html)
  captured at the error site is written to a sibling `*_traceback.txt`
  before the error propagates (so the caller’s scratch-finalize still
  marks the run `.FAILED`). Stale logs from a prior run of the stage are
  removed first (the log dir lives outside the cleaned `out_dir`).
  `NULL` (default) disables per-run logging. In
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md),
  pass a quoted expression when the path references the branch variable
  (e.g. `log_file = quote(file.path("outputs", "logs", sprintf("mainSim_rep%02d.log", rep_index)))`).

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  and
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  gain `mem_workers` and `mem_frac` arguments that bound terra’s
  per-process memory
  (`terraOptions(memmax = mem_frac * this node's RAM / mem_workers)`) so
  that N crew workers sharing a node do not collectively OOM it. terra’s
  default `memfrac` is a per-process fraction of RAM applied with no
  cross-worker coordination, so concurrent workers each hoarding rasters
  can exceed total RAM – this SIGKILLed concurrent `mainSim` replicates
  in fire-spread. `mem_workers` (the number of workers per node)
  defaults to `getOption("SpaDES.targets.mem_workers")` so a pipeline
  can set it once for every stage; node RAM is read from `/proc/meminfo`
  capped by any cgroup limit (container-aware), and terra’s scratch is
  pointed at the fast per-run subdir so any spill is local. `NULL`
  (default) leaves terra unchanged.

- [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  gains `pattern` and `iteration` arguments for `targets` dynamic
  branching, so a stage can run as one branch per element
  (e.g. `pattern = quote(map(rep_index))`) with per-branch
  `out_dir`/`seed` passed as quoted expressions referencing the branch
  variable
  (e.g. `out_dir = quote(file.path("outputs", "mainSim", sprintf("rep%02d", rep_index)))`,
  `seed = quote(rep_index)`). The branched primary iterates as `"list"`
  by default (since
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  returns a list per branch) and the companion `<name>_files` target
  maps over the primary so each branch tracks its own saved files; an
  unbranched call (`pattern = NULL`, the default) is unchanged.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  and
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  gain a `clean_out_dir` argument (default `TRUE`, preserving the
  existing wipe-before-run behaviour). Set `FALSE` for a post-processing
  stage whose `out_dir` is the shared per-study-area PARENT that holds
  the per-replicate sub-directories it reads (e.g. the `mode = "multi"`
  NRV / burn summaries, which aggregate across `out_dir/rep%02d/`):
  wiping would delete the very rep outputs the stage consumes. Such
  stages overwrite their own outputs in place.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  and
  [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  gain a `loadOrder` argument passed through to
  `SpaDES.core::simInitAndSpades(loadOrder=)`, for setting an explicit
  module load/init order when a stage’s automatic inference is ambiguous
  or broken (e.g. a module carrying `loadOrder` metadata that references
  a module absent from the stage).

- [`sim_objects()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_objects.md)
  loads an upstream manifest’s outputs into memory (on the worker) and
  returns them as a named list for `SpaDES.core::simInit(objects=)` –
  the counterpart to
  [`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md).
  Use it for spatial handoff objects a downstream module touches in
  `.inputObjects()` (which runs during `simInit()`, before `inputs=`
  load), e.g. `Biomass_borealDataPrep` reading
  `sim$studyArea`/`sim$rasterToMatch`;
  [`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)
  remains right for objects only needed once events run. `terra`
  rasters/vectors load lazily, so it is cheap even for large layers.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  no longer attaches module `reqdPkgs` before the run (the
  `attach_reqd_pkgs()` helper is removed). It was redundant: `simInit()`
  already loads each module’s `reqdPkgs` – including nested/child
  modules – via [`require()`](https://rdrr.io/r/base/library.html)
  whenever `spades.loadReqdPkgs` is `TRUE` (its default, which the
  firewall leaves untouched); `spades.useRequire = FALSE` only changes
  the loader, it does not disable loading. The earlier
  `factorValues2()`/`pemisc` “could not find function” failure was
  actually an unpinned runtime `getModule("Biomass_core@development")`
  fetch in `Biomass_speciesFactorial`/`Biomass_borealDataPrep` fetching
  a version that under-declared the dep, since fixed module-side by
  pinning `Biomass_core`.

- [`outputs_spec()`](https://github.com/FOR-CAST/SpaDES.targets/reference/outputs_spec.md)
  gains per-object `qs` and `csv` groups
  ([`qs2::qs_save`](https://rdrr.io/pkg/qs2/man/qs_save.html) and
  [`data.table::fwrite`](https://rdrr.io/pkg/data.table/man/fwrite.html)),
  so a stage can declare `qs2`/csv saves through the same helper instead
  of hand-building the `outputs` data.frame;
  [`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)
  maps them back to
  [`qs2::qs_read`](https://rdrr.io/pkg/qs2/man/qs_read.html) /
  [`data.table::fread`](https://rdrr.io/pkg/data.table/man/fread.html).
  SpaDES.targets only emits the `fun`/`package` strings (the actual save
  runs in `SpaDES.core` on the worker), so this adds no dependencies.
  (`csv` uses `fwrite` – no row names, unlike
  [`utils::write.csv`](https://rdrr.io/r/utils/write.table.html).)

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  resolves each `simInit(inputs=)` `file` to an absolute path (against
  the working directory, i.e. the project root on a worker) just before
  the run: `SpaDES.core` resolves a *relative* input `file` against
  `inputPath`, which would send a project-relative
  `outputs/preamble/x.tif` manifest path to
  `inputs/outputs/preamble/x.tif`. The stored manifest stays
  project-relative/portable; only the in-flight `simInit()` call sees
  the absolute path.

- [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md)
  now keeps manifest file paths PROJECT-relative even when a stage
  writes through a symlinked subdir to shared storage (e.g. `outputs`
  symlinked to NFS): the symlink-resolved absolute path is
  re-relativized to the project root (the deepest shared path component,
  `outputs/preamble/x.tif`) rather than relativized into an
  `../../../../mnt/...` escape that fails to resolve in a downstream
  `simInit(inputs=)`.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  now clears `out_dir` at the start of each run so a re-run regenerates
  cleanly;
  [`terra::writeRaster()`](https://rspatial.github.io/terra/reference/writeRaster.html)/`writeVector()`
  and module-side saves do not overwrite, so leftover files from a prior
  (e.g. failed) run would otherwise error.

- `extract_components()` is removed in favour of
  [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md).
  **Breaking change**: replace `extract_components(sim, plain, spatial)`
  (write named spatial objects to per-object file paths) with declaring
  saves via
  [`outputs_spec()`](https://github.com/FOR-CAST/SpaDES.targets/reference/outputs_spec.md)
  / `simInit(outputs=)` and reading the resulting manifest with
  [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md).

- [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md)
  extracts a stage’s saved files dynamically from `outputs(sim)` after a
  run, returning a `manifest` data.frame plus a `files` vector. This
  captures runtime-determined output sets – per-timestep saves, module
  `registerOutputs()` dumps, and `Plots()` figures – that did not need
  to be declared a priori.

- [`outputs_spec()`](https://github.com/FOR-CAST/SpaDES.targets/reference/outputs_spec.md)
  builds a `simInit(outputs=)` table for terra and RDS objects grouped
  by save function, expanded over `saveTime`.

- `outputs_spec(vect = )` now also handles modules that still emit
  `sf`/`sfc` objects: when `sf` is installed,
  [`terra::writeVector()`](https://rspatial.github.io/terra/reference/writeVector.html)
  methods coercing `sf`/`sfc` to `SpatVector` are registered on load, so
  the terra-first save path works for not-yet-converted modules (e.g. a
  preamble module); a bridge, unused once a module emits `SpatVector`
  directly.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  gains `objects`, `inputs`, and `outputs` arguments mapping directly
  onto the `simInitAndSpades()` arguments of the same name, directs each
  stage’s saved outputs to `out_dir`, and returns the
  [`extract_outputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/extract_outputs.md)
  manifest. **Breaking change**: the former `inputs` argument (an
  in-memory object list) is now `objects`.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  runs each stage in a unique subdir under `paths$scratchPath` (so
  concurrent runs don’t collide) and treats it as transient storage: a
  successful run removes it, an R-level failure keeps it (renamed
  `*.FAILED`) for error inspection, and stale subdirs left by earlier
  failed or killed runs are swept at the start of the next run once
  older than `scratch_retain_days` (default 7) – so scratch never
  accumulates as long-term storage.

- [`sim_inputs()`](https://github.com/FOR-CAST/SpaDES.targets/reference/sim_inputs.md)
  builds a `simInit(inputs=)` table from an upstream manifest, so a
  downstream stage reloads file-backed outputs itself; pass the
  companion `<stage>_files` target to register the file-content
  dependency.

- [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  now emits a primary target (the output manifest) plus a single
  companion `<name>_files` `format = "file"` target tracking every saved
  file, instead of one file target per declared spatial object.
  **Breaking change**: the `spatial` argument is removed and
  `inputs`/`outputs`/`objects` map onto the
  [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  arguments of the same name.

- initial version.

- [`tar_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/tar_simspades.md)
  target factory: runs one `simInitAndSpades()` stage and emits its
  components as targets (plain objects + one `format = "file"` target
  per spatial output); no `simList` is serialized.

- [`run_simspades()`](https://github.com/FOR-CAST/SpaDES.targets/reference/run_simspades.md)
  worker: runs a stage under the safe options and extracts its
  components.

- [`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md)
  /
  [`with_spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/with_spades_safe_options.md):
  the options “firewall” that makes `targets` the sole cache and
  disables known-destructive / non-headless-safe
  `reproducible`/`SpaDES.core` behaviours. Audited against `SpaDES.core`
  3.1.2.9016 / `reproducible` 3.1.1.9062: adds
  `spades.saveSimOnExit = FALSE` (dev default `TRUE` would serialize the
  simList), `spades.browserOnError = FALSE` and
  `reproducible.interactiveOnDownloadFail = FALSE` (guards against
  hanging a non-interactive worker on a
  [`browser()`](https://rdrr.io/r/base/browser.html) or a download
  prompt); replaces the dead `reproducible.useTerra` with
  `reproducible.rasterRead = "terra::rast"` and keeps
  `reproducible.shapefileRead = "terra::vect"` (now a meaningful
  override); sets both `spades.cacheChaining` and the renamed-away
  `spades.allowSequentialCaching`. A `strict` argument turns the
  development diagnostics (`spades.debug`, `spades.moduleCodeChecks`,
  `spades.testMemoryLeaks`, `spades.keepCompleted`) back on, which the
  production default leaves off.

- [`write_spatial()`](https://github.com/FOR-CAST/SpaDES.targets/reference/write_spatial.md)
  /
  [`read_spatial()`](https://github.com/FOR-CAST/SpaDES.targets/reference/read_spatial.md)
  /
  [`is_spatial()`](https://github.com/FOR-CAST/SpaDES.targets/reference/is_spatial.md):
  terra-first spatial file-target helpers.

- [`provenance_manifest()`](https://github.com/FOR-CAST/SpaDES.targets/reference/provenance_manifest.md):
  record R/platform, `renv.lock` digest, module submodule commits, and
  output digests.
