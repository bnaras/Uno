# Uno solver options

Every option the linked Uno accepts in the \`options\` argument of
\[uno_solve()\], with its declared type (\`"integer"\`, \`"double"\`,
\`"bool"\` or \`"string"\`), as read from Uno's C API option iterator.

## Usage

``` r
uno_options()
```

## Value

A data frame with the columns \`name\` and \`type\`, one row per option,
sorted by name.

## Examples

``` r
opts <- uno_options()
head(opts)
#>                               name    type
#> 6              BQPD_kmax_heuristic  string
#> 35    LBFGS_max_skips_before_reset integer
#> 46                       LP_solver  string
#> 34        LSR1_pivot_max_magnitude  double
#> 44           LS_backtracking_ratio  double
#> 43 LS_scale_duals_with_step_length    bool
opts[opts$name == "preset", ]
#>      name   type
#> 82 preset string
```
