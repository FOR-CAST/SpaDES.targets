# Evaluate code with the safe SpaDES options set

Temporarily sets
[`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md)
(optionally merged with `.options`) for the duration of `code`,
restoring the previous options afterwards. Require, reproducible,
SpaDES.tools and SpaDES.core, where installed, are loaded first, so the
defaults they set for these options when they load are what is restored.
A package that first loaded during `code` would otherwise leave those
options unset afterwards, for whatever runs next in the process.

## Usage

``` r
with_spades_safe_options(code, .options = list(), strict = FALSE)
```

## Arguments

- code:

  Code to evaluate.

- .options:

  A named `list` of extra options to merge over (and override)
  [`spades_safe_options()`](https://github.com/FOR-CAST/SpaDES.targets/reference/spades_safe_options.md).

- strict:

  If `TRUE`, turn the development diagnostics back **on**
  (`spades.debug`, `spades.moduleCodeChecks`, `spades.testMemoryLeaks`,
  `spades.keepCompleted`), which the production default (`FALSE`) leaves
  off for speed/memory. Use during development to validate modules.

## Value

The value of `code`, invisibly if `code` is invisible.

## Examples

``` r
with_spades_safe_options(getOption("reproducible.useCache"))
#> [1] FALSE
```
