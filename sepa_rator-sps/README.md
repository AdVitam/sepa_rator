# sepa_rator-sps

Swiss Payment Standards (SPS) XSD schema for [sepa_rator](https://github.com/AdVitam/sepa_rator). Required by `sps.sct.09`, the default Swiss credit transfer; the other `sps.*` profiles use the ISO schemas.

```ruby
gem 'sepa_rator-sps'
```

Bundler auto-requires `sepa_rator/sps`, which registers the schema directory with `SEPA.register_schema_root` — no further setup needed.
