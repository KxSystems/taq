TESTDATE: "D"$first .z.x

([parseToMemory]): use `...taq

t: use `kx.test;
t.setDefaults ([verbose:0b])

/ Assertion inputs are evaluated in the namespace of the test module, hence values are passed via mocks
mockAll: {[d] key[d] t.mock' value d;}

/ Asserts that each value of dictionary `checks` is true
assertChecks: {[checks]
  t.mock[`checks; checks];
  {t.assertTrue["checks`", string x; ([name: string x])]} each key checks;
  }

assertErrors: {[f; cases]
  mockAll ([f; TESTDATE]);
  {t.assertError[x`input; x`expected; ([name: x`name])]} each cases;
  }

inMemoryChecks: {[(trade; quote; master; exnames)]
  ([nonEmpty: all 0 < count each (trade; quote; master; exnames);
    simpleSelect: 0 < count asc select sum size by exch: exnames ex from trade;
    asofJoin: 0 < count aj[`sym`time; trade; select sym, time, bid, ask from quote];
    floatTypes: "ffff" ~ (meta[trade][`price; `t]; meta[trade][`size; `t]; meta[quote][`bid; `t]; meta[quote][`ask; `t])])
  }

///////////////////////////////////////////////////////////
t.feature `parseToMemoryParams;
assertErrors[parseToMemory; (
  ([name: "too many parameters"; input: {f["test/data/bysym"; TESTDATE; 3; `dummyparameter]}; expected: "Too many parameters passed"]);
  ([name: "dictionary type check"; input: {f["test/data/bysym"; TESTDATE; `notadictionary]}; expected: "Dictionary is expected as last parameter"]);
  ([name: "batch size check"; input: {f["test/data/bysym"; TESTDATE; ([batchsize: 499])]}; expected: "non-zero batchsize cannot be smaller than 500 (bytes), got 499"]);
  ([name: "negative batch size"; input: {f["test/data/bysym"; TESTDATE; ([batchsize: -1])]}; expected: "non-zero batchsize cannot be smaller than 500 (bytes), got -1"]);
  ([name: "reversed letter range"; input: {f["test/data/bysym"; TESTDATE; ([letters: "Z-A"])]}; expected: "Invalid letter format. Must be in form START-END, for example A-K, got Z-A"]);
  ([name: "lowercase letter range"; input: {f["test/data/bysym"; TESTDATE; ([letters: "a-z"])]}; expected: "Invalid letter format. Must be in form START-END, for example A-K, got a-z"]);
  ([name: "non-letter range"; input: {f["test/data/bysym"; TESTDATE; ([letters: "1-9"])]}; expected: "Invalid letter format. Must be in form START-END, for example A-K, got 1-9"]))];

t.feature `parseToMemoryDefault;
assertChecks inMemoryChecks parseToMemory["test/data/bysym"; TESTDATE];

t.feature `parseToMemoryLetters;
assertChecks inMemoryChecks parseToMemory["test/data/bysym"; TESTDATE; ([letters:"X-Y"])];

/ a space in a symbol, as in "ZEOW W", becomes a dot
assertChecks {[(trade; quote; master; exnames)]
  syms: (exec distinct sym from trade), (exec distinct sym from quote), exec sym from master;
  ([symbolType: 11 11 11h ~ type each (trade `sym; quote `sym; (0!master) `sym);
    noSpace: not any syms like "* *";
    dotted: `ZEOW.W in syms])
  } parseToMemory["test/data/bysym"; TESTDATE];

t.feature `parseToMemoryNoBatching;
assertChecks inMemoryChecks parseToMemory["test/data/bysym"; TESTDATE; ([batchsize: 0])];

t.feature `parseToMemoryBatchSize;
assertChecks inMemoryChecks parseToMemory["test/data/bysym"; TESTDATE; ([batchsize: 500])];

t.feature `parseToMemoryCustomLogger;
logged: ();
assertChecks inMemoryChecks parseToMemory["test/data/bysym"; TESTDATE; ([logger: ([info: {logged,:: enlist x}])])];
assertChecks ([loggerCalled: 0 < count logged]);

t.feature `parseToMemoryUnsorted;
(trade; quote; ; ): parseToMemory["test/data/bysym"; TESTDATE; ([sortcols: ()])];
assertChecks ([tradeTimeNotSorted: not `s = meta[trade][`time; `a];
  quoteTimeNotSorted: not `s = meta[quote][`time; `a]]);

t.feature `parseToMemorySortedBySym;
(trade; quote; ; ): parseToMemory["test/data/bysym"; TESTDATE; ([sortcols: `sym; symattr: `p])];
assertChecks ([tradeSymParted: `p = meta[trade][`sym; `a];
  quoteSymParted: `p = meta[quote][`sym; `a]]);

t.feature `parseToMemoryNoSymAttr;
(trade; quote; ; ): parseToMemory["test/data/bysym"; TESTDATE; ([symattr: `])];
assertChecks ([tradeSymNoAttr: ` = meta[trade][`sym; `a];
  quoteSymNoAttr: ` = meta[quote][`sym; `a]]);

t.feature `parseToMemoryBatchSizeInvariance;
full: parseToMemory["test/data/bysym"; TESTDATE; ([batchsize: 0])];
/ 500 bytes is shorter than or close to the header lines, 10000000 reads each file in one batch
assertChecks (`$"batchsize",/: string sizes)!full ~/: {parseToMemory["test/data/bysym"; TESTDATE; ([batchsize: x])]} each sizes: 500 501 600 1000 4096 10000000;

/ with test symbols excluded and a single letter, some batches have no record left after filtering
filtered: parseToMemory["test/data/bysym"; TESTDATE; ([letters: "Z-Z"; batchsize: 0])];
assertChecks (`$"filteredBatchsize",/: string sizes)!filtered ~/: {parseToMemory["test/data/bysym"; TESTDATE; ([letters: "Z-Z"; batchsize: x])]} each sizes;

t.feature `parseToMemoryMergedQuoteFile;
/ test/data/bytime holds the same data as test/data/bysym, with the quotes merged into one file and sorted by time
canonical: {[dir; params] {cols[x] xasc x} each 2#parseToMemory[dir; TESTDATE; params]};
cases: ([allLetters: ([letters: "A-Z"]);
  oneLetter: ([letters: "Y-Y"]);
  oneLetterBatched: ([letters: "Y-Y"; batchsize: 500]);
  oneLetterWithTestSymbols: ([letters: "Y-Y"; includetestsymbols: 1b])]);
assertChecks {canonical["test/data/bytime"; x] ~ canonical["test/data/bysym"; x]} each cases;

t.feature `parseToMemoryRetryAfterFailure;
/ a directory with a master file but no trade file fails after the master table was loaded
partialDir: first system "mktemp -d";
system "cp test/data/bysym/EQY_US_ALL_REF_MASTER_*.psv test/data/bysym/SPLITS_US_ALL_BBO_*.psv ", partialDir;
failed: @[{parseToMemory[x; TESTDATE]; 0b}; partialDir; {1b}];
retried: parseToMemory["test/data/bysym"; TESTDATE; ([batchsize: 0])];
system "rm -rf ", partialDir;
assertChecks ([loadFailed: failed; noStaleRows: full ~ retried]);

t.feature `parseToMemoryMasterColumns;
header: "|" vs first read0 `$":test/data/bysym/EQY_US_ALL_REF_MASTER_", (string[TESTDATE] except "."), ".psv";
/ loads a copy of the test data whose master file was rewritten by the shell command `edit`
loadWithMaster: {[edit]
  dir: first system "mktemp -d";
  system "cp test/data/bysym/*.psv ", dir;
  file: "EQY_US_ALL_REF_MASTER_", (string[TESTDATE] except "."), ".psv";
  system edit, " test/data/bysym/", file, " > ", dir, "/", file;
  res: parseToMemory[dir; TESTDATE];
  system "rm -rf ", dir;
  res};
/ the fixtures have no security traded on 24X, hence it is set for all of them
populated: loadWithMaster "sed '2,$s/0$/1/'";
/ master files without the TradedOn24X field are still accepted
old: loadWithMaster "cut -d'|' -f1-", string count[header] - 1;
assertChecks ([noColumnDropped: count[header] = count cols full 2;
  tradedOn24XRead: all populated[2]`tradedOn24X;
  tradedOn24XDefault: not any old[2]`tradedOn24X]);

t.feature `parseToMemoryMissingQuoteFiles;
assertErrors[parseToMemory; (
  ([name: "quotes requested"; input: {f["test/data/bysym"; TESTDATE; ([letters: "A-A"; tbls: enlist `quote])]}; expected: "No quote files for date 2026.04.01 and letters A-A in test/data/bysym"]);
  ([name: "default tables"; input: {f["test/data/bysym"; TESTDATE; ([letters: "A-A"])]}; expected: "No quote files for date 2026.04.01 and letters A-A in test/data/bysym"]))];
noQuoteRequest: parseToMemory["test/data/bysym"; TESTDATE; ([letters: "A-A"; tbls: `master`trade])];
assertChecks ([notNeededWithoutQuotes: 3 = count noQuoteRequest]);

///////////////////////////////////////////////////////////
t.teardown[];
r: t.getReport[];
if[count f: select feature, name, status, actual: details@\:`actual from r where status<>`pass;
  -2 "Failed tests:"; -2 .Q.s f; exit 1];

-1 "All ", string[count r], " parseToMemory tests passed";

if[not any "-debug" ~/: .z.x; exit 0]
