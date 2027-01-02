# Taq Module Release Notes

_This document provides the version history of the KDB-X Taq Module, detailing released versions, fixes, and improvements._

## 3.1.0

**Release Date**: 2027-01-02

### Fixes and Improvements

- Faster parsing: the `Symbol` field is parsed as symbol instead of string, and only its distinct values are converted. Parsing into memory with multiple threads takes about 30% less time.
- Leading and trailing spaces of `Symbol` are now dropped, they used to be replaced by dots. NYSE files are not known to contain such values.

## 3.0.3

**Release Date**: 2027-01-02

### Fixes and Improvements

- Fixing log messages
- Increasing default batch size

## 3.0.2

**Release Date**: 2027-01-01

### Fixes and Improvements

- **NUC**: `size` of `trade` is `float` instead of `real`, in the parsed tables and in all schemas of `taq.schemas`. `real` cannot hold all fractional trade volumes exactly, and `sum` of a `real` column is also of type `real`, which loses many shares on a full day of data.
- Databases created by earlier versions store this column as `real`. Convert or rebuild them before adding partitions created by this version.
- The column takes twice the space in memory and on disk (before compression).

## 3.0.1

**Release Date**: 2027-01-01

### Fixes and Improvements

- Bug fix: `downloadTAQ.sh` and `preparePSVs.sh` failed if NYSE had not published the quote file of a letter. The letter is now skipped with a warning. The trade and master files, and at least one quote file, are still required.

## 3.0.0

**Release Date**: 2027-01-01

### Fixes and Improvements

- **NUC**: `price` of `trade`, and `bid` and `ask` of `quote` are `float` instead of `real`, in the parsed tables and in all schemas of `taq.schemas`. `real` cannot hold all TAQ prices exactly: it loses cents on large prices and digits on sub-penny trade prices.
- Databases created by earlier versions store these columns as `real`. Convert or rebuild them before adding partitions created by this version.
- These columns take twice the space in memory and on disk (before compression).
- New `master` column `tradedOn24X`. It was silently dropped before. It is `0b` for PSV files without the `TradedOn24X` field.
- Bug fix: `parseToDisk` failed after writing the data when `tbls` excluded `trade` or `quote`.
- **NUC**: if `quote` is in `tbls` (the default) and no quote file matches the date and `letters`, an error is raised before anything is loaded or published. Previously `parseToMemory` and `parseToDisk` failed with an unclear error and `streamToPubSub` published no quotes.
- **NUC**: `parseToDisk` rejects `linked:1b` if `master` is not in `tbls`.
- Bug fix: with quotes merged into one file (`EQY_US_ALL_BBO_*.psv`, as produced by `sort.sh`), the `letters` option was not applied to quotes. Quotes of other letters, including test symbols, were loaded or published.
- Bug fix: batch processing (`batchsize` other than `0`) lost the first data row of the second batch when the first batch contained only the header, or all its records were filtered out.
- Bug fix: after a failed `parseToMemory` call, the next call returned the rows loaded before the failure in addition to its own.
- Bug fix: `parseToDisk` left the compression setting `.z.zd` changed. It now restores the previous value.
- **NUC**: a negative `batchsize` and a `letters` value that is not an ascending range of capital letters are rejected.
- **NUC**: `parseToMemory` no longer runs garbage collection. Call `.Q.gc[]` after it if you want unused memory returned to the operating system.
- Scripts:
  - Bug fix: `sort.sh` did not keep the original order of records with the same time. Sort your data again if you depend on this order, for example in as-of joins.
  - Bug fix: running `preparePSVs.sh` or `sort.sh` again after a failed or interrupted run could silently lose data.
  - Bug fix: `sort.sh` and `preparePSVs.sh` ignored some errors, for example a full disk.
  - Bug fix: `downloadTAQ.sh` saved HTTP error pages as data files. It now stops with an error.
  - Bug fix: `preparePSVs.sh` removed the last line even if it was not an `END` line.
  - **NUC**: `preparePSVs.sh` stops with an error if the existing trade or master file was prepared with a smaller `--size`. Previously the result was incomplete.
  - The scripts check that bash is 4.4 or later. `preparePSVs.sh` no longer requires `gawk`.
  - New option `--help`.

## 2.1.0

**Release Date**: 2026-10-22

### Fixes and Improvements

- Improved schema handling, see submodules `taq.schemas`
- **NUC**: `getSchemas` is renamed to schemas submodule.

## 2.0.0

**Release Date**: 2026-10-21

### Fixes and Improvements

- **NUC**: `parseToTP` is renamed to `streamToPubSub`.
- **NUC**: `streamToPubSub` expects a connection handle as third parameter instead of a TP address. The handle is not closed by `streamToPubSub`.
- `streamToPubSub` supports Reliable Transport (RT): any connection handle other than an int handle (e.g. a publisher function created by `.rt.pub`) is treated as an RT publisher.
- New `streamToPubSub` options:
  - `updFn` to override the update function `.u.upd`.
  - `endtime` to ignore records after a given time.
- `streamToPubSub` scheduling fix: batches are sent at the time of their last row relative to the first batch, so processing time no longer accumulates as drift.
- Bug fix: custom `logger` option was rejected as unknown parameter.
- Bug fix: log message `Data successfully persisted` was printed before processing a file.

## 1.3.1

**Release Date**: 2026-06-17

### Fixes and Improvements

- New function `getSchemas` to get the schema of `master`, `trade` and `quote` tables.

## 1.3.0

**Release Date**: 2026-05-19

### Fixes and Improvements

- New function `parseToTP` (and `script/sort.sh`) to publish data to TP as if data arrived from the exchange.

## 1.2.0

**Release Date**: 2026-05-17

### Fixes and Improvements

- **getCSVs.sh** improvements:
  - disk-efficient (in-place) file manipulation.
  - `master` and `trade` file filtering based on the first letter
- **NUC**: more flexible `parseToMemory`:
  - sorting column is now configurable via `sortcols`: parameter `sortbytime` is replaced by parameter `sortcols`
  - attribute on `sym` is now configurable via `symattr`: parameter `grouped` is replaced by parameter `symattr`

## 1.1.0

**Release Date**: 2026-03-19

### Fixes and Improvements

- New function (`parseToMemory`) to parse data into memory.
- New `parseToDisk` option `linked` to create linked columns to master.
- **NUC**: Values of `exnames` are now strings instead of symbols.
- **NUC**: `compparam` requires table-specific compression parameters.

## 1.0.1

**Release Date**: 2026-03-12

### Fixes and Improvements

- Quote column name fix: `Bsize` -> `bsize`.
- Improved input parameter validation.
- Documentation fixes.

## 1.0.0

**Release Date**: 2026-03-02

The Taq module is designed for benchmarking and is based on the [KX Taq scripts](https://github.com/KxSystems/kdb-taq). Key differences compared to [taq.k](https://github.com/KxSystems/kdb-taq/blob/master/taq.k) include:

- Rewritten code from k to q.
- Destination directory is now configurable.
- Added support for compression.
- Introduced a new parameter to filter by the first letter of the Symbol.
- Enhanced error handling.
- Improved code quality.
- Added an option to drop test symbols.
- Columns are written in parallel for better performance.
- Batch processing support for a smaller memory footprint.
- Function documentation now uses qdoc syntax.
