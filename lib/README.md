# MoonRIS

MoonBit library for bibliographic records in RIS format. The core has no external dependencies.

```moonbit
let record = @moonris.Record("JOUR", [
  @moonris.Field("AU", "Lee, May"),
  @moonris.Field("AU", "王明"),
])
let authors = record.values("AU")
```

Run `moon test` in this directory. Licensed under MIT.
