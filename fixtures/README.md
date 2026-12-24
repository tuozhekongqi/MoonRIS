# Example inputs

These small files are for reproducible checks. They describe test cases, not users or field studies.

- [import.ris](import.ris) contains two invented records with repeated tags, bilingual text, a blank line in an abstract and a local `U9`. It is already in MoonRIS canonical form.
- [missing-er.ris](missing-er.ris) is the synthetic three-record recovery example. Lines 10–12 end without `ER`. The `TY` on line 13 begins a new valid record.
- [journal.ris](journal.ris) begins with factual metadata for Hadley Wickham's [Tidy Data](https://www.jstatsoft.org/article/view/v059i10), [DOI 10.18637/jss.v059.i10](https://doi.org/10.18637/jss.v059.i10), published 12 September 2014. The volume and issue are also indexed by [Crossref](https://api.crossref.org/works/10.18637/jss.v059.i10). This hand-entered fixture uses `JO` and separate `SP` and `EP` tags. It omits the publisher's abstract. The remaining entries are invented to test recovery, literal names, a partial date and a skipped book.

Run `python -X utf8 tools/demo.py` from the repository root. The script checks actual files, source locations, JSON values and the complete text rendered by MoonCite. It uses a fresh temporary directory unless given `--output <new-directory>`. Expected child exit codes of 1 are checked explicitly. The script exits 0 only if all three scenarios pass.
