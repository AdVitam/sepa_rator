# sepa_rator — Ruby gem for creating SEPA XML files

[![Build Status](https://github.com/AdVitam/sepa_rator/workflows/Test/badge.svg?branch=master)](https://github.com/AdVitam/sepa_rator/actions)

Successor to [salesking/sepa_king](https://github.com/salesking/sepa_king) (unmaintained since 2022).
Adds support for newer SEPA schemas and a **profile-based architecture** that makes
national variants (CFONB for France, DK/DFÜ for Germany, …) first-class.

## Features

- **Credit transfers** (`pain.001`), instant ones included, and **direct debits** (`pain.008`)
- National rules picked from a `country: :fr` hint: characters, addresses, amounts, instruments
- Every file is validated against its XSD: a value is either written or rejected with an error, never lost
- Postal addresses, contact details, LEI, UETR, mandate amendments, regulatory reporting, Swiss QR references

## Requirements

- Ruby 3.3+ (tested up to 4.1)
- ActiveModel and ActiveSupport 7.0+ (tested up to 8.1)
- Nokogiri 1.17+

## Installation

```ruby
gem 'sepa_rator', '~> 3.0'
```

Before `:v13`/`:v12`, German, Austrian and Swiss files are validated against a national XSD, shipped in a companion gem:

```ruby
gem 'sepa_rator-dk'  # country: :de
gem 'sepa_rator-at'  # country: :at
gem 'sepa_rator-sps' # country: :ch, credit transfers
```

Bundler loads them, no setup needed. Upgrading from 2.x? Read
[the list of breaking changes](DOCUMENTATION.md#upgrading-from-2x).

## Quick start

### Credit transfer

```ruby
sct = SEPA::CreditTransfer.new(
  name: 'Acme Ltd',
  bic:  'BNPAFRPPXXX',
  iban: 'FR7630006000011234567890189'
)

sct.add_transaction(
  name:                   'Supplier GmbH',
  iban:                   'DE21500500009876543210',
  amount:                 102.50,
  reference:              'INV-123',
  remittance_information: 'Invoice 123'
)

xml = sct.to_xml
```

### Direct debit

```ruby
sdd = SEPA::DirectDebit.new(
  name:                'Acme Ltd',
  bic:                 'BNPAFRPPXXX',
  iban:                'FR7630006000011234567890189',
  creditor_identifier: 'FR72ZZZ123456'
)

sdd.add_transaction(
  name:                      'Customer SA',
  iban:                      'DE21500500009876543210',
  amount:                    39.99,
  reference:                 'SUB/2025-08/001',
  mandate_id:                'MND-2025-001',
  mandate_date_of_signature: Date.new(2025, 1, 15)
)

xml = sdd.to_xml
```

`add_transaction` raises `SEPA::ValidationError` on invalid data, `to_xml` raises
`SEPA::SchemaValidationError` when the XSD rejects the file (see [Errors](DOCUMENTATION.md#errors)).

## Choosing a profile

A profile holds the XSD and the rules a file must follow. By default it is the generic EPC (SEPA) one.

### By country

`country:` is the country of **the bank that receives and processes the file**, your own bank, not the
beneficiary's or the payer's. A company with a French bank writes `country: :fr`, even to pay German suppliers.

```ruby
SEPA::CreditTransfer.new(country: :fr, name: 'Acme SAS', iban: 'FR7630006000011234567890189')
# => SEPA::Profiles::CFONB::SCT_13
```

| `country:` | Namespace | Rules |
|---|---|---|
| _none_, or any other SEPA country | `SEPA::Profiles::EPC` | EPC rulebook |
| `:fr` 🇫🇷 | `SEPA::Profiles::CFONB` | CFONB |
| `:de` 🇩🇪 | `SEPA::Profiles::DK` | Deutsche Kreditwirtschaft (GBIC) |
| `:at` 🇦🇹 | `SEPA::Profiles::AT` | PSA |
| `:ch` 🇨🇭 | `SEPA::Profiles::SPS` | Swiss Payment Standards, CHF and EUR |
| `:es` 🇪🇸 | `SEPA::Profiles::ES` | AEB |
| `:be` 🇧🇪 | `SEPA::Profiles::BE` | Febelfin |
| `:gb` 🇬🇧 | `SEPA::Profiles::GB` | SEPA in EUR, domestic payments in GBP |

A country outside the SEPA area raises `SEPA::UnknownCountryError`. What some countries ask for beyond their profile is in
[Notes by country](DOCUMENTATION.md#notes-by-country).

### By version

| | Credit transfer | Direct debit |
|---|---|---|
| `:latest` (default) | `:v13` (`pain.001.001.13`) | `:v12` (`pain.008.001.12`) |
| The one in the EPC, CFONB, DK and SIX guides: pin it if your bank does not take the latest | `:v09` (`pain.001.001.09`) | `:v08` (`pain.008.001.08`) |
| Older | `:v03` (`pain.001.001.03`) | `:v02` (`pain.008.001.02`) |

```ruby
SEPA::CreditTransfer.new(country: :fr, version: :v03, name: 'Acme SAS', iban: 'FR7630006000011234567890189')
# => SEPA::Profiles::CFONB::SCT_03
```

An unknown version raises `SEPA::UnsupportedVersionError`, which lists the available ones.

### By constant

```ruby
SEPA::CreditTransfer.new(
  profile: SEPA::Profiles::DK::SCT_09_GBIC5,
  name: 'Acme GmbH', iban: 'DE21500500009876543210'
)
```

Each namespace has `SCT_03`, `SCT_09`, `SCT_13`, `SDD_02`, `SDD_08` and `SDD_12`; the DK ones end with `_GBIC3` (`03`,
`02`) or `_GBIC5`. `profile:` cannot be combined with `country:` or `version:`. It is the only way to reach
[your own profiles](DOCUMENTATION.md#custom-profiles) and `SEPA::Profiles::ISO`, which holds the raw ISO schemas and the
old EPC ones (`SCT_EPC_002_03`, `SCT_EPC_003_03`, `SDD_EPC_002_02`, `SDD_EPC_003_02`).

## Documentation

All the fields, the national rules, addresses, characters, errors and custom profiles:
[DOCUMENTATION.md](DOCUMENTATION.md).

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Contributors

- [Original contributors](https://github.com/salesking/sepa_king/graphs/contributors) (salesking/sepa_king)
- [sepa_rator contributors](https://github.com/AdVitam/sepa_rator/graphs/contributors)

## Resources

- [ISO 20022 message definitions](https://www.iso20022.org/iso-20022-message-definitions)
- [EPC rulebooks](https://www.europeanpaymentscouncil.eu/document-library)
- [CFONB guides](https://www.cfonb.org/espaces-telechargements/documents)
- [EBICS / DK data formats](https://www.ebics.de/de/datenformate)
- [Swiss Payment Standards (SIX)](https://www.six-group.com/en/products-services/banking-services/payment-standardization/standards/iso-20022.html)
- [Bank of England ISO 20022 handbook](https://www.bankofengland.co.uk/payment-and-settlement/rtgs-renewal-programme/iso-20022-handbook)

## License

Released under the [MIT License](LICENSE.txt).

- Originally copyright (c) 2013-2022 Georg Leciejewski (SalesKing), Georg Ledermann.
- Copyright (c) 2025-2026 Advitam — fork, maintenance, profile-based architecture.
