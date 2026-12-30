# Changelog

Successor to [salesking/sepa_king](https://github.com/salesking/sepa_king) (unmaintained since 2022).

## [Unreleased]

## [3.0.0] - 2026-12-30

See [Upgrading from 2.x](DOCUMENTATION.md#upgrading-from-2x).

### Added

- Instant credit transfers: `local_instrument: 'INST'`, and `'ITP'` in Switzerland; DK and ES profiles refuse to mix them with ordinary transfers in one message
- Spain (ES) profiles with the AEB guidelines (`country: :es`)
- Belgium (BE) profiles with the Febelfin guidelines (`country: :be`)
- `debtor_identifier` and `debtor_identifier_scheme` (`Dbtr/Id`), which some Finnish banks require
- `electronic_signature` (`ElctrncSgntr`), required for an EPC e-mandate
- Service levels `SDVA` and `NURG` in GBP (GB), `SDVA` in AT `:v03`/`:v09`, and local instrument `SDCL` in ES
- `clearing_id` (`ClrSysMmbId`) in ISO profiles and SPS credit transfers; SPS requires a CH or LI IBAN, and reads the debtor's from it when there is no BIC
- SPS rules (guide 2026): QR-IBAN with a checked `QRR` reference, checked creditor references, SEPA and domestic payments, instant payments in CHF
- Greek, Bulgarian and typographic characters are transliterated instead of lost
- Hybrid addresses: town and country with up to two address lines
- SEPA countries `AL`, `GG`, `GI`, `IM`, `JE`, `MD`, `ME`, `MK` and `RS`
- Dates can be a `Date`, `Time`, `DateTime` or `YYYY-MM-DD` string
- `SEPA::SchemaValidationError#transaction_references` names the transactions at fault, or those of the payment block at fault, and its message gives the number of the transaction
- CI: Ruby 4.1, Rails 7.2 and RuboCop

### Changed

- **BREAKING**: Ruby 3.3 and Nokogiri 1.17 are the minimum versions; companion gems require `sepa_rator ~> 3.0`
- **BREAKING**: `requested_date` defaults to today (credit transfer) or tomorrow (direct debit); 1999-01-01 is refused
- **BREAKING**: unknown visible characters become `.` instead of being removed
- **BREAKING**: references and identifiers with a leading, trailing or double `/` are refused in SEPA profiles, mandate references included
- **BREAKING**: the payer's address is required when a bank is outside the EEA, in SEPA direct debits and in CFONB and ES credit transfers
- **BREAKING**: `:be` refuses an invalid `BBA` reference and, in `:v08`/`:v12` direct debits, a structured reference without the issuer `BBA` or `ISO`
- **BREAKING**: an `initiating_party_scheme` that is an ISO code, such as `BANK` or `SREN`, is written in `Cd` instead of `Prtry`, and refused in lowercase
- **BREAKING**: `ChrgBr` defaults to `SLEV` with the `SEPA` service level only
- **BREAKING**: structured and hybrid addresses require a town, and an address needs more than a country
- **BREAKING**: `message_identification` refuses `|`, `creation_date_time` requires a full ISO 8601 date and time
- **BREAKING**: values that were ignored are refused: `initiation_source_provider` without a name, a reference type or issuer without reference, unknown keys in nested hashes, account fields of `original_creditor_account`
- **BREAKING**: transactions are frozen by `add_transaction`, `transactions` and `grouped_transactions` are frozen collections, texts are frozen strings
- **BREAKING**: a text the character set empties, or leaves without any of its letters and digits, is refused
- **BREAKING**: a field missing from the schema raises `SEPA::SchemaValidationError` in `to_xml`, no longer `SEPA::ValidationError`
- **BREAKING**: so does a wrong length or code in an address, contact details, `regulatory_reportings` or `instructions_for_creditor_agent`, and a too long `initiating_party_identifier`
- **BREAKING**: `same_mandate_new_debtor_agent` (SMNDA) is written in `OrgnlDbtrAcct` (current EPC rulebook), except in `iso.pain.008.002.02` and `iso.pain.008.003.02`
- **BREAKING**: `same_mandate_new_debtor_agent` combined with `original_debtor_account` is refused
- **BREAKING**: `same_mandate_new_debtor_agent` refuses anything but `true`, `false` and `nil`
- **BREAKING**: SPS profiles refuse a QR-IBAN without `QRR` reference or as the debtor account, `QRR` in a SEPA payment and any reference type other than `QRR` and `SCOR`, and invalid `SCOR` references in domestic payments
- **BREAKING**: SPS profiles refuse the `SEPA` service level in CHF
- **BREAKING**: SPS profiles require the `bic` of a foreign creditor, except in a SEPA payment
- **BREAKING**: the account is checked against the profile in `to_xml`, no longer in `new`
- **BREAKING**: profile validators receive each transaction, frozen, in `add_transaction`, then the message in `to_xml`; `Profile#with` replaces `validators` and stages instead of merging them
- **BREAKING**: an explicit `service_level: nil` is kept in EUR instead of becoming `SEPA`; SEPA profiles refuse it
- **BREAKING**: a blank text is left out of the file instead of being refused; blank codes, references and dates are still refused
- **BREAKING**: a boolean, a collection or an object given as a text is refused instead of being written in its Ruby form or ignored
- **BREAKING**: credit transfers refuse the `agent_lei` of the creditor's bank without its `bic`, except in ISO and SPS profiles
- **BREAKING**: direct debits refuse an `address` or `agent_lei` of the message account that no payment block writes
- **BREAKING**: SPS direct debits follow the EPC guide: its character set, and addresses made of address lines only are accepted
- **BREAKING**: direct debits write the creditor identifier in `InitgPty` only without an `initiating_party_*` (EPC guide), and never in CFONB profiles (CFONB guide), as in the AT PSA profiles already
- **BREAKING**: a lowercase `structured_remittance_reference_type` is refused
- **BREAKING**: a message can no longer be copied with `dup` or `clone`, both would have sent the same payments
- **BREAKING**: `NestedModelValidator` is now `SEPA::NestedModelValidator`
- `valid?` on a message also checks the rules of the profile
- ISO profiles accept any uppercase `service_level` of 1 to 4 characters
- The 999,999,999.99 limit applies to SEPA payments only
- XML generation is faster, and its cost is linear in the number of payment blocks
- Documentation rewritten

### Removed

- **BREAKING**: `SEPA::Profiles::NL`, `country: :nl` uses the generic EPC profiles
- **BREAKING**: profile `capabilities`, `supports?`, `accepts?`, `accept_transaction`, `extras`, `aliases:`, `ProfileFeatures#merge` and `#[]`, `Builders::Context#group`, the `family:` argument of `set_country_default` and the `min_amount`, `requires_bic`, `instr_for_cdtr_agt_code_type` and address features; the XSD and `SEPA::Rules` replace them
- **BREAKING**: `SEPA::BICValidator::V03_REGEX` and `V09_REGEX`, replaced by `REGEX`
- **BREAKING**: builders duplicated between credit transfers and direct debits, replaced by `SEPA::Builders::GroupHeader` and `SEPA::Builders::Transaction`
- **BREAKING**: `SEPA::DebtorAddress` and `SEPA::CreditorAddress`, replaced by `SEPA::Address`
- **BREAKING**: undocumented helpers `Address#lines_only?`, `#structured?` and `#uses_address_lines?`, `Transaction::DEFAULT_REQUESTED_DATE`, `SEPA::StageList` and `SEPA::Validators`
- **BREAKING**: the unused schema `pain.008.001.02.chsdd.02.xsd` of `sepa_rator-sps`

### Fixed

- `QRR` and other proprietary reference types are written in `Prtry`
- `initiating_party_scheme: 'BANK'` is accepted by the AT credit transfers
- Large amounts are written exactly instead of being rounded through a float
- CFONB, GB and NL accept addresses made of address lines only
- SPS credit transfers without a debtor BIC are valid
- Your bank, or the debtor's in a direct debit, is also written as `NOTPROVIDED` when only its LEI is known, as the EPC requires
- Umlauts in decomposed Unicode are kept where the profile allows them
- Binary strings are read as UTF-8, invalid bytes become `.` instead of being removed
- A `Hash` or an object of the wrong class given as an address, contact or account raises `SEPA::ValidationError` instead of `NoMethodError`
- **BREAKING**: payments in different currencies no longer share a payment block
- A transaction to which a custom validator adds an error is refused instead of being paid
- `batch_id` finds a reference the character set changed
- Identical `creditor_account` objects share one payment block
- Changing the string given as `message_identification` or `creation_date_time` no longer changes the message
- Values dropped without an error are now written or refused, `original_creditor_account` included
- Phone numbers of 31 to 35 characters, which the schemas allow, are accepted in contact details
- `original_creditor_account` can be combined with `original_debtor_account` or SMNDA
- `dk.sdd.02.gbic3`: SMNDA amendments failed XSD validation
- `dk.sdd.02.gbic3` and the old EPC direct debit schemas accept `initiating_party_bic`

## [2.2.0] - 2026-11-25

### Added

- Profile capabilities `:agent_lei` (`FinInstnId/LEI`), `:contact_details` (`CtctDtls`), `:account_address` (message account `PstlAdr`) and `:structured_address` (`PstlAdr` beyond `Ctry` and `AdrLine`)
- `Profile#with` accepts `{ remove: [...] }` for capabilities and validators
- `ProfileFeatures#exclusive_initiating_party`: `InitgPty` holds `Nm` or `Id`, never both

### Changed

- **BREAKING**: `:lei` covers `InitgPty/Id/OrgId/LEI` only; a custom profile emitting `FinInstnId/LEI` must add `:agent_lei`
- **BREAKING**: a custom `Profile.new` must declare `:contact_details`, `:account_address` and `:structured_address` to emit `CtctDtls`, the message account `PstlAdr` and structured address fields
- **BREAKING**: a field the profile does not support raises `SEPA::ValidationError` naming the field and the capability, instead of `SEPA::SchemaValidationError` at `to_xml`
- **BREAKING**: a per-transaction `creditor_account` setting `initiating_party_*` raises `SEPA::ValidationError` instead of being ignored
- **BREAKING**: `initiating_party_scheme` without `initiating_party_identifier` is invalid instead of being dropped
- Schema validation errors keep the element name; only values of 20 characters or more are redacted
- `activesupport` is now a declared runtime dependency (same range as `activemodel`)
- The initiation source capability is checked only by `initiation_source_name=`; the redundant checks at construction, in `to_xml` and in the group header builder are removed
- `Profile#capabilities` is a frozen `Set`

### Fixed

- Date validations (requested date, mandate date of signature) use `Date.current`, i.e. the application time zone when set. Around midnight a mandate signed today in e.g. Europe/Vienna was rejected as being in the future on a UTC clock. `Time.zone` is per thread and defaults to UTC under Rails (`config.time_zone`); without it the system date applies
- `require 'sepa_rator'` works outside Rails: `date` and `time` are loaded explicitly
- AT PSA profiles (v02/v03/v08/v09) write a single `InitgPty` child and keep the creditor identifier in `CdtrSchmeId` only
- AT PSA profiles reject `CtctDtls`; v08/v09 also reject the agent LEI and the message account address
- DK GBIC profiles reject `CtctDtls`; GBIC5 also rejects the agent LEI
- EPC AOS direct debit profiles reject `CtctDtls`
- SPS v09 rejects `CtctDtls`, which its XSD allows in `InitgPty` only
- AT v02/v03, DK GBIC3 and the EPC AOS profiles reject structured address fields; their XSDs accept `Ctry` and `AdrLine` only

## [2.1.0] - 2026-11-21

### Fixed

- Per-profile character sets: DK keeps `&*$%` and umlauts and transliterates other accents; EPC, CFONB, NL, GB and the EPC AOS schemas (`pain.001.002/003`, `pain.008.002/003`) transliterate to basic Latin per EPC217-08; AT and SPS follow their XSD sets; ISO keeps Unicode
- Identifiers (`EndToEndId`, `InstrId`, `CdtrRefInf/Ref`, mandate id, initiating party id) are restricted to the SEPA identifier set
- Free-text fields previously left unconverted (`AddtlRmtInf`, `InstrInf`, regulatory reporting, initiation source) are now cleaned
- Country codes are validated as two uppercase letters

### Changed

- Text conversion happens when the message admits the account or transaction, using `profile.features.charset`
- `convert_text` is removed in favour of `SEPA::Charset` (`profile.features.charset.text`)

## [2.0.2] - 2026-10-09

### Changed

- Align the development and release toolchains with Ruby 4.0
- Bound runtime dependencies below the next major: `ibandit < 2`, `nokogiri < 2` (`activemodel < 9` unchanged)
- Raise the declared minimums to the oldest versions that pass the test suite: `activemodel >= 7.0.1` (7.0.0 fails to load on Ruby 3.2), `ibandit >= 1.0.1` (1.0.0 raises `ArgumentError` on `valid?`), `nokogiri >= 1.13.5` (older releases cannot compile the SPS XSD pattern)
- ibandit 1.36 changes the German "invalid check digits" error message

### Added

- CI job testing the minimum supported dependency versions (`gemfiles/minimum.gemfile`, Ruby 3.2)
- Rails 8.0 in the CI matrix
- Dependabot for bundler and GitHub Actions

## [2.0.1] - 2026-07-23

### Changed

- Publish to RubyGems via trusted publishing (OIDC) instead of a long-lived API key
- Bump simplecov to 1.0.0, migrate `add_filter` to `skip`
- Bundle update (rubocop, rubocop-rspec, nokogiri, ibandit, i18n and other transitive deps); migrate simple regex matchers to `include` (rubocop-rspec)

## [2.0.0] - 2026-06-07

### Changed

- **BREAKING**: AT/DK/SPS XSD schemas extracted to companion gems `sepa_rator-at`, `sepa_rator-dk` and `sepa_rator-sps` — add the relevant gem(s) to your Gemfile to validate `at.*`/`dk.*`/`sps.*` profiles (core gem shrinks from ~2.8 MB to ~0.8 MB installed, 283 KB to 73 KB packaged)

### Added

- `SEPA.register_schema_root` to register additional XSD schema directories
- Actionable error naming the missing companion gem when a country XSD is absent

## [1.3.1] - 2026-04-17

### Added

- `initiating_party_scheme` on `DebtorAccount` to emit `SchmeNm/Prtry` under `InitgPty/Id/OrgId/Othr`

## [1.3.0] - 2026-04-16

### Added

- Netherlands (NL) profiles with Betaalvereniging guidelines (`country: :nl`)

## [1.2.0] - 2026-04-15

### Added

- United Kingdom (GB) profiles for CHAPS and SEPA (`country: :gb`)
- Austria (AT) profiles with PSA/Stuzza XSD validation (`country: :at`)

### Changed

- Add Ruby 4.0 to CI test matrix (Rails 8.1 only)
- Extract shared `Validators::MinAmount` from `Validators::DK::MinAmount`
- Use `File.open` instead of `File.read` for XSD loading to support `xs:include`/`xs:redefine`
- README: condense Features section and add supported schemas & profiles table

## [1.1.0] - 2026-04-12

### Added

- Swiss Payment Standards (SPS) profiles for Switzerland (`country: :ch`).
  Extends ISO with EUR+CHF support, structured addresses, and country code
  requirement. Profiles: `sps.sct.03`, `sps.sct.09`, `sps.sct.13`,
  `sps.sdd.02`, `sps.sdd.08`, `sps.sdd.12`.
- Legacy v03/v02 profiles for EPC (`epc.sct.03`, `epc.sdd.02`), CFONB
  (`cfonb.sct.03`, `cfonb.sdd.02`), and DK (`dk.sct.03.gbic3`,
  `dk.sdd.02.gbic3`). These cover pain.001.001.03 and pain.008.001.02
  which remain widely used until November 2026.
- Vendor DK XSD files: GBIC5 (`pain.001.001.09_GBIC_5.xsd`,
  `pain.008.001.08_GBIC_5.xsd`) and GBIC3 (`pain.001.001.03_GBIC_3.xsd`,
  `pain.008.001.02_GBIC_3.xsd`). DK profiles now validate against the
  real Deutsche Kreditwirtschaft schemas instead of the ISO baseline.
- Vendor SPS XSD file (`pain.001.001.09.ch.03.xsd`) for Swiss CT schema
  validation.
- Enforce `requires_country_code_on_address` profile feature — validates
  that postal addresses include a country code when the profile mandates it.

## [1.0.0] - 2026-04-11

### Breaking

- `SEPA::CreditTransfer.new` / `SEPA::DirectDebit.new` now take
  `country:` / `version:` / `profile:` keyword arguments; `to_xml` takes
  no arguments. The string-based `to_xml('pain.001.001.09')` API is
  removed, along with `SEPA::PAIN_*` constants and `SCHEMA_FEATURES`.
- Profile compatibility is enforced at `Message.new` (account vs. profile)
  and `add_transaction` (transaction vs. profile). Previously some of
  these checks ran only at `to_xml`. Callers must now catch
  `SEPA::ValidationError` earlier in the flow. All profile-related errors
  now raise `SEPA::ValidationError` (not `SEPA::SchemaValidationError`)
  and carry `[profile.id]` in the message.
- Transaction compatibility uses `Transaction#compatible_with?(profile)`
  instead of `schema_compatible?(schema_name)`.
- Swiss variant (`pain.001.001.03.ch.02`) dropped.
- `SEPA::XmlBuilder` is now a stateless helper module (`module_function`)
  taking explicit arguments; consumers can no longer mix it in.
- XSDs moved from `lib/schema/pain.*.xsd` to `lib/schema/iso/pain.*.xsd`.

### Added

- `SEPA::Profile` value object and `SEPA::ProfileRegistry` — profiles
  describe a full variant (XSD, namespace, features, validators,
  builder stages) and compose via `#with`.
- National profiles: `SEPA::Profiles::ISO`, `EPC`, `CFONB` (🇫🇷),
  `DK` (🇩🇪).
- Public resolution via `country:` / `version:` — `country: :fr` picks
  CFONB, `country: :de` picks DK, unknown countries fall back to EPC.
- `SEPA::UnsupportedVersionError` with `country`, `version`,
  `available_versions`.

### Fixed

- XSD cache collision when two profiles share an ISO schema name but
  point to different XSD files (the cache is now keyed by
  `profile.xsd_path`).

## [0.16.0] - 2026-04-08

### Breaking

- Unknown attributes on `Account.new`, `Transaction.new`, etc. now raise `ActiveModel::UnknownAttributeError` instead of `ArgumentError`
- `SEPA::IBANValidator::REGEX` constant removed — use `IBANValidator.valid_iban?` instead
- Invalid `creditor_account` on `DirectDebitTransaction` now propagates detailed validation errors instead of the generic `'is not correct'` message

### Changed

- Replace `iban-tools` dependency with `ibandit` (GoCardless) — stricter country-specific IBAN validation, enriched error messages
- Replace custom `AttributeInitializer` with `ActiveModel::Model`
- Replace duplicated nested validation blocks with reusable `NestedModelValidator`

### Added

- `IBANValidator.valid_iban?` class method for standalone IBAN validation
- `SEPA.mod97_valid?` shared helper for ISO 7064 Mod 97-10 checksum
- `LEIValidator` now verifies mod-97 checksum (was format-only)

## [0.15.0] - 2026-04-06

### Changed

- Gem renamed from `sepa_king` to `sepa_rator`

### Added

- Support for `pain.001.001.09`, `pain.001.001.13`, `pain.008.001.08`, `pain.008.001.12` schemas
- BICFI element support for newer schemas (replaces BIC)
- RPRE sequence type for `pain.008.001.08`/`.12`
- Optional UETR field (UUIDv4) for newer schemas
- Extended PostalAddress fields (CareOf, BldgNm, Floor, Room, etc.)
- Instruction priority (`InstrPrty`: HIGH/NORM)
- Account-level postal address support for Credit Transfer (debtor) and Direct Debit (creditor)
- Flexible charge bearer (`charge_bearer`) with support for DEBT, CRED, SHAR, SLEV
- Original mandate ID support in amendment information (`original_mandate_id`)
- Credit transfer schema features: `InitnSrc`, `InstrForDbtrAgt`, `InstrForCdtrAgt`, `MndtRltdInf`, `RgltryRptg`, enhanced `RemittanceInformation`
- LEI (Legal Entity Identifier) on `FinInstnId` and `OrgId` (v09/v13)
- `BICOrBEI` / `AnyBIC` in `OrganisationIdentification`
- ContactDetails (`CtctDtls`) on parties — `SEPA::ContactDetails` class
- Complete `RegulatoryReporting` with `Authrty`, `Tp`, `Dt`, `Ctry`, `Amt`
- `LEIValidator` for reuse in external models

### Changed

- Minimum Ruby version: 3.2 (was 2.7)
- Minimum ActiveModel version: 7.0 (was 6.1)
- `SCHEMA_FEATURES` centralized hash for schema-dependent behavior
- Architecture: `AttributeInitializer`, `SchemaValidation`, `XmlBuilder` concerns, `Data.define` grouping value objects
- Full Rubocop compliance, `frozen_string_literal` on all files

### Fixed

- `known_schemas` guard in `schema_compatible?` (cross-family schemas now raise properly)
- XSD cache race condition with double-checked locking
- Empty string BIC rejection for Swiss schemas
- BIC validator now accepts `BICFIDec2014Identifier` pattern for v09/v13 schemas

### Security

- Replaced `send` with `public_send` in all validators
- Attribute allowlisting in `initialize` — unknown attributes raise `ArgumentError`
- Thread-safe schema cache with `Mutex`
- UTF-8 encoding enforcement in `convert_text`
- Strengthened input validation for amounts, text fields, and identifiers

## [0.14.0] - 2022

Last release by [salesking/sepa_king](https://github.com/salesking/sepa_king).
See [original releases](https://github.com/salesking/sepa_king/releases) for prior history.
