test_that("spades_safe_options disables the destructive/unsafe behaviours", {
  opts <- spades_safe_options()
  expect_identical(opts$reproducible.useCache, FALSE)
  expect_identical(opts$spades.useRequire, FALSE)
  expect_identical(opts$spades.saveSimOnExit, FALSE) # never serialize a simList
  expect_identical(opts$spades.browserOnError, FALSE) # don't hang a worker
  expect_identical(opts$reproducible.interactiveOnDownloadFail, FALSE) # headless download guard
  expect_identical(opts$spades.recoveryMode, FALSE) # dev default is ON
})

test_that("spades_safe_options keeps spread() and spread2() on the R implementation", {
  expect_identical(spades_safe_options()$spades.useSpreadCpp, FALSE)
  expect_identical(spades_safe_options(strict = TRUE)$spades.useSpreadCpp, FALSE)
  withr::with_options(list(spades.useSpreadCpp = TRUE), {
    with_spades_safe_options(expect_identical(getOption("spades.useSpreadCpp"), FALSE))
    expect_identical(getOption("spades.useSpreadCpp"), TRUE)
  })
})

test_that("spades_safe_options keeps simInit() from building studyArea from studyAreaReporting", {
  expect_identical(spades_safe_options()$spades.studyAreaFromReporting, FALSE)
  expect_identical(spades_safe_options(strict = TRUE)$spades.studyAreaFromReporting, FALSE)
  withr::with_options(list(spades.studyAreaFromReporting = TRUE), {
    with_spades_safe_options(expect_identical(getOption("spades.studyAreaFromReporting"), FALSE))
    expect_identical(getOption("spades.studyAreaFromReporting"), TRUE)
  })
})

test_that("spades.studyAreaFromReporting is the name SpaDES.core reads", {
  skip_if_not_installed("SpaDES.core", "3.3.0.9003")
  expect_true("spades.studyAreaFromReporting" %in% names(SpaDES.core::spadesOptions()))
})

test_that("spades_safe_options sends an honest user agent, keeping the caller's own", {
  honest <- "^R/[0-9.]+ reproducible \\(\\+https://github\\.com/PredictiveEcology/reproducible\\)$"
  withr::with_options(list(reproducible.useragent = NULL), {
    expect_match(spades_safe_options()$reproducible.useragent, honest)
  })
  ## reproducible's default is what forestInputs replaces with a browser's: not kept
  withr::with_options(
    list(reproducible.useragent = "https://github.com/PredictiveEcology/reproducible"),
    {
      expect_match(spades_safe_options()$reproducible.useragent, honest)
      with_spades_safe_options(expect_match(getOption("reproducible.useragent"), honest))
      expect_identical(
        getOption("reproducible.useragent"),
        "https://github.com/PredictiveEcology/reproducible"
      )
    }
  )
  withr::with_options(list(reproducible.useragent = "my-client/1.0"), {
    expect_identical(spades_safe_options()$reproducible.useragent, "my-client/1.0")
  })
  ## anything but one non-empty string is replaced, not kept
  for (bad in list(c("a", "b"), NA_character_, "", 1)) {
    withr::with_options(list(reproducible.useragent = bad), {
      expect_match(spades_safe_options()$reproducible.useragent, honest)
    })
  }
})

test_that("with_spades_safe_options leaves the defaults of a package first loaded inside it", {
  skip_if_not_installed("callr")
  skip_if_not_installed("reproducible")
  ## the subprocess loads SpaDES.targets from the library, so this needs the package installed
  skip_if(!nzchar(Sys.getenv("_R_CHECK_PACKAGE_NAME_")), "needs the installed package")
  got <- callr::r(function() {
    loadNamespace("SpaDES.targets")
    before <- "reproducible" %in% loadedNamespaces()
    SpaDES.targets::with_spades_safe_options(loadNamespace("reproducible"))
    list(
      before = before,
      after = getOption("reproducible.useCache"),
      default = reproducible::reproducibleOptions()[["reproducible.useCache"]]
    )
  })
  expect_false(got$before) # else the test proves nothing
  expect_false(is.null(got$after))
  expect_identical(got$after, got$default)
})

test_that("with_spades_safe_options leaves the defaults of a package named in .options", {
  skip_if_not_installed("callr")
  skip_if(!nzchar(Sys.getenv("_R_CHECK_PACKAGE_NAME_")), "needs the installed package")
  ## a package that sets its option's default when it loads, as packages do
  src <- file.path(withr::local_tempdir(), "optpkg")
  dir.create(file.path(src, "R"), recursive = TRUE)
  writeLines(
    c(
      "Package: optpkg",
      "Version: 0.0.1",
      "Title: Test",
      "Description: Test package.",
      "License: GPL-3",
      "Author: A B",
      "Maintainer: A B <a@b.c>"
    ),
    file.path(src, "DESCRIPTION")
  )
  writeLines("", file.path(src, "NAMESPACE"))
  writeLines(
    ".onLoad <- function(libname, pkgname) if (is.null(getOption('optpkg.flag'))) options(optpkg.flag = 'default')",
    file.path(src, "R", "zzz.R")
  )
  lib <- withr::local_tempdir()
  callr::rcmd("INSTALL", c("--no-test-load", "-l", lib, src), fail_on_status = TRUE)
  got <- callr::r(
    function(lib) {
      .libPaths(c(lib, .libPaths()))
      loadNamespace("SpaDES.targets")
      before <- "optpkg" %in% loadedNamespaces()
      inside <- SpaDES.targets::with_spades_safe_options(
        {
          loadNamespace("optpkg")
          getOption("optpkg.flag")
        },
        .options = list(optpkg.flag = "set")
      )
      list(before = before, inside = inside, after = getOption("optpkg.flag"))
    },
    args = list(lib = lib)
  )
  expect_false(got$before) # else the test proves nothing
  expect_identical(got$inside, "set")
  expect_identical(got$after, "default")
})

test_that(".option_packages names the installed package each option belongs to", {
  expect_identical(.option_packages(NULL), character(0))
  ## no dot, a leading dot, an empty name, no such package: none
  expect_identical(.option_packages(c("nodot", ".plots", "", "notapackage.x")), character(0))
  expect_identical(.option_packages(c("withr.a", "withr.b")), "withr")
  ## the longest prefix that names an installed package
  skip_if_not_installed("data.table")
  expect_identical(.option_packages("data.table.verbose"), "data.table")
  expect_identical(.option_packages("datatable.verbose"), character(0))
})

test_that("spades_safe_options keeps spatial reads terra-first (live option names)", {
  opts <- spades_safe_options()
  expect_identical(opts$reproducible.rasterRead, "terra::rast") # live successor of useTerra
  expect_identical(opts$reproducible.useTerra, TRUE) # old name kept for cross-version safety
  expect_identical(opts$reproducible.shapefileRead, "terra::vect") # override dev default sf::st_read
})

test_that("spades_safe_options sets both the old and renamed sequential-caching option", {
  opts <- spades_safe_options()
  expect_identical(opts$spades.cacheChaining, FALSE)
  expect_identical(opts$spades.allowSequentialCaching, FALSE)
})

test_that("dev diagnostics are off under the production default and on under strict", {
  lean <- spades_safe_options(strict = FALSE)
  expect_identical(lean$spades.debug, FALSE)
  expect_identical(lean$spades.moduleCodeChecks, FALSE)
  expect_identical(lean$spades.testMemoryLeaks, FALSE)
  expect_identical(lean$spades.keepCompleted, FALSE)

  strict <- spades_safe_options(strict = TRUE)
  expect_identical(strict$spades.debug, TRUE)
  expect_identical(strict$spades.moduleCodeChecks, TRUE)
  expect_identical(strict$spades.testMemoryLeaks, TRUE)
  expect_identical(strict$spades.keepCompleted, TRUE)
})

test_that("with_spades_safe_options sets options and restores them", {
  withr::local_options(reproducible.useCache = TRUE)
  inside <- with_spades_safe_options(getOption("reproducible.useCache"))
  expect_identical(inside, FALSE)
  expect_identical(getOption("reproducible.useCache"), TRUE)
})

test_that("with_spades_safe_options merges .options overrides", {
  val <- with_spades_safe_options(
    getOption("reproducible.useCache"),
    .options = list(reproducible.useCache = TRUE)
  )
  expect_identical(val, TRUE)
})

test_that("with_spades_safe_options threads strict through", {
  val <- with_spades_safe_options(getOption("spades.moduleCodeChecks"), strict = TRUE)
  expect_identical(val, TRUE)
})
