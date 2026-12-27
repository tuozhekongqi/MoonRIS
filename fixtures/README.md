# Example inputs

These small files are for reproducible checks. They describe test cases, not users or field studies.

- [import.ris](import.ris) contains two invented records with repeated tags, bilingual text, a blank line in an abstract and a local `U9`. It is already in MoonRIS canonical form.
- [missing-er.ris](missing-er.ris) is the synthetic three-record recovery example. Lines 10–12 end without `ER`. The `TY` on line 13 begins a new valid record.
- [journal.ris](journal.ris) begins with factual metadata for Hadley Wickham's [Tidy Data](https://www.jstatsoft.org/article/view/v059i10), [DOI 10.18637/jss.v059.i10](https://doi.org/10.18637/jss.v059.i10), published 12 September 2014. The volume and issue are also indexed by [Crossref](https://api.crossref.org/works/10.18637/jss.v059.i10). This hand-entered fixture uses `JO` and separate `SP` and `EP` tags. It omits the publisher's abstract. The remaining entries are invented to test recovery, literal names, a partial date and a skipped book.
- [screening.ris](screening.ris) has three synthetic IDs, audit notes and `N1` values following the [ASReview RIS labels](https://asreview.readthedocs.io/en/stable/lab/data_format.html#ris-file-format). Only B lacks an `ER`. The [test](../tools/test_cli.py) checks the exact ownership and order of the two notes on each accepted record.
- [ambiguous.ris](ambiguous.ris) is a five-line synthetic example. The line `ER - prose` inside an abstract may split a record in a downstream importer. See the [reader comparison](../tools/README.md).
- [asreview.ris](asreview.ris) mixes `TI/T1`, `AB/N2` and `AU/A1` with a full date, an alternative year, an illustrative URL and three screening states. It is the [targeted export example](../examples/review/README.md).
- [asreview-wrap.ris](asreview-wrap.ris) reproduces three LAB import problems in one invented record. Its local fields follow the title, abstract and year. The DOI starts with an empty entry and repeats. One group author and one keyword each span two lines.

Run `python -X utf8 tools/demo.py` from the repository root. The script checks actual files, source locations, JSON values and the complete text rendered by MoonCite. It uses a fresh temporary directory unless given `--output <new-directory>`. Expected child exit codes of 1 are checked explicitly. The script exits 0 only if all three scenarios pass.
