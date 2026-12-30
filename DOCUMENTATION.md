# sepa_rator: reference

Installation, first examples and the choice of a profile (`country:`, `version:`, `profile:`) are in the
[README](README.md).

- [Message](#message)
- [Account](#account)
- [Transactions](#transactions)
- [Addresses](#addresses)
- [Characters](#characters)
- [Instant credit transfers](#instant-credit-transfers)
- [Switzerland](#switzerland)
- [Notes by country](#notes-by-country)
- [Remittance information](#remittance-information)
- [Mandate amendments](#mandate-amendments)
- [Contact details](#contact-details)
- [Instructions for the banks](#instructions-for-the-banks)
- [Regulatory reporting](#regulatory-reporting)
- [Rules by profile](#rules-by-profile)
- [Fields by version and profile](#fields-by-version-and-profile)
- [Errors](#errors)
- [Custom profiles](#custom-profiles)
- [Validators](#validators)
- [Upgrading from 2.x](#upgrading-from-2x)

A blank text counts as `nil`, but a blank code, reference or date is refused: leaving it out could change the payment.
Only what the README and this page describe is public: anything else can change in any version.
Lengths below are the widest ones: an older schema can be stricter, and the XSD has the last word in `to_xml`. It is the
only one to check those of addresses, contact details, instructions for the creditor's bank and regulatory reports.

## Message

`SEPA::CreditTransfer` and `SEPA::DirectDebit` share these members.

| Member | Notes |
|---|---|
| `message_identification=` | Max 35 characters among `A-Za-z0-9+?/-:().,'` and space. Default: a random `MSG/…` |
| `creation_date_time=` | `Time`, `DateTime` or ISO 8601 string. Default: now |
| `initiation_source_name=`, `initiation_source_provider=` | Software that wrote the file, `:v13` credit transfers only. Max 140 and 35 characters; the provider needs a name |
| `transactions`, `amount_total` | What was added so far. The list is frozen: use `add_transaction` |
| `batches`, `batch_id(reference)` | `PmtInfId` of all the payment blocks, or of the one holding a transaction |

```ruby
sct = SEPA::CreditTransfer.new(name: 'Acme Ltd', iban: 'FR7630006000011234567890189')
sct.message_identification = 'PAYROLL/2026-01'
sct.creation_date_time = Time.now

sct.add_transaction(name: 'Jane Doe', iban: 'DE21500500009876543210', amount: 1200, reference: 'JAN-1')
sct.batch_id('JAN-1') # => "PAYROLL/2026-01/1"
```

Transactions that share the same date, instrument, service level, priority, charge bearer, … are grouped in one
payment block (`PmtInf`).

## Account

Your own account: the debtor of a credit transfer, the creditor of a direct debit.

| Attribute | Notes |
|---|---|
| `name` | **Required**, max 70 characters |
| `iban` | **Required**, uppercase, no space |
| `creditor_identifier` | **Required** for a direct debit. It also identifies the sender of the file (`InitgPty`) without an `initiating_party_*`, except with `:fr` and with `:at` in `:v02`/`:v08` |
| `bic` | 8 or 11 characters. Optional except in the old `pain.001.002.03` and `pain.008.002.02` |
| `clearing_id` | National bank code instead of a BIC: [Swiss](#switzerland) credit transfers and ISO profiles only |
| `agent_lei` | LEI of your bank |
| `address` | `SEPA::Address`, see [Addresses](#addresses) |
| `contact_details` | `SEPA::ContactDetails`, see [Contact details](#contact-details) |
| `initiating_party_bic`, `initiating_party_lei` | Identify the sender of the file (`InitgPty`). Refused in a transaction's `creditor_account` |
| `initiating_party_identifier` | Same, credit transfer only: the number some banks give for bulk payments |
| `initiating_party_scheme` | Scheme of this identifier, max 35 characters. An ISO code (`BANK`, `CUST`, `SREN` for a SIREN, `SRET` for a SIRET, …) is written in `Cd` and must be uppercase, any other name goes in `Prtry` |
| `debtor_identifier`, `debtor_identifier_scheme` | Credit transfer only: the same pair for the account holder (`Dbtr`), when the bank asks for it |

```ruby
sct = SEPA::CreditTransfer.new(
  name: 'Debtor Inc.',
  iban: 'DE87200500001234567890',
  bic:  'BANKDEFFXXX',
  agent_lei: '529900T8BM49AURSDO55',
  initiating_party_identifier: 'DE98ZZZ09999999999',
  address: SEPA::Address.new(
    street_name: 'Hauptstrasse', building_number: '42',
    post_code: '10115', town_name: 'Berlin', country_code: 'DE'
  )
)
```

## Transactions

`add_transaction` validates a transaction, converts its texts and stores a frozen copy. Your own objects are not
modified.

| Attribute | Notes |
|---|---|
| `name` | **Required**, max 70 characters |
| `iban` | **Required**, uppercase, no space |
| `amount` | **Required**, positive, rounded to 2 decimals |
| `currency` | Default: `'EUR'` |
| `bic`, `agent_lei` | Bank of the other party. In a credit transfer, the LEI needs the BIC, except in the ISO and SPS profiles |
| `reference` | End-to-end reference, max 35 characters. Default: `'NOTPROVIDED'` |
| `instruction` | Reference for your bank only, max 35 characters |
| `uetr` | Tracking identifier, a lowercase UUID v4 |
| `requested_date` | Default and minimum: today for a credit transfer, tomorrow for a direct debit. Checked by `add_transaction` only: write the file the same day |
| `batch_booking` | One booking per batch (`true`, the default) or per transaction (`false`) |
| `remittance_information` | Max 140 characters, see [Remittance information](#remittance-information) |
| `purpose_code` | Purpose of the transaction, max 4 characters (`SALA`, `PENS`, `SUPP`, …) |
| `instruction_priority` | `HIGH` or `NORM`, not in SEPA direct debits |
| `charge_bearer` | `SLEV`, `SHAR`, `DEBT` or `CRED`. Default: `SLEV`, or nothing for a credit transfer whose service level is not `SEPA` |
| `ultimate_debtor_name`, `ultimate_creditor_name` | When it is not the account holder, max 70 characters |

A date is a `Date`, `Time`, `DateTime` or `'YYYY-MM-DD'` string. Bank holidays are not checked.
A `Time` counts for the day it shows in its own zone: convert a UTC time first, with `in_time_zone`.

### Credit transfer

| Attribute | Notes |
|---|---|
| `service_level` | `SEPA`, another uppercase code of up to 4 characters where the [profile](#rules-by-profile) allows it, or `nil`. Default: `SEPA` in EUR, `nil` otherwise. An explicit `nil` is kept |
| `local_instrument` | `INST` for an [instant transfer](#instant-credit-transfers), or `SDCL` with `:es` |
| `category_purpose` | Purpose of the whole batch, max 4 characters (`SALA`, …) |
| `clearing_id` | National bank code of the creditor: domestic [Swiss](#switzerland) payments and ISO profiles only |
| `creditor_address`, `creditor_contact_details` | `SEPA::Address`, `SEPA::ContactDetails` |
| `credit_transfer_mandate_id`, `credit_transfer_mandate_date_of_signature`, `credit_transfer_mandate_frequency` | `:v13` only. Frequency: `YEAR`, `MNTH`, `QURT`, `MIAN`, `WEEK`, `DAIL`, `ADHO`, `INDA` or `FRTN` |

See also [Instructions for the banks](#instructions-for-the-banks) and [Regulatory reporting](#regulatory-reporting).

### Direct debit

| Attribute | Notes |
|---|---|
| `mandate_id` | **Required**, max 35 characters |
| `mandate_date_of_signature` | **Required**, not in the future |
| `electronic_signature` | Reference of the validation of an electronic mandate, max 1025 characters, on one line, never transliterated. Required for an EPC e-mandate, forbidden for a paper one: the gem does not know which one yours is |
| `local_instrument` | `CORE` (default) or `B2B`, the same for the whole message |
| `sequence_type` | `OOFF` (default), `FRST`, `RCUR` or `FNAL` |
| `creditor_account` | `SEPA::CreditorAccount` to use instead of the message account. When every transaction has one, the message account only names the sender: its `iban` and `bic` are not written, its `address`, `agent_lei` and `clearing_id` are refused, and in AT its `contact_details` |
| `debtor_address`, `debtor_contact_details` | `SEPA::Address`, `SEPA::ContactDetails` |

```ruby
sdd = SEPA::DirectDebit.new(
  name: 'Creditor Inc.', iban: 'DE87200500001234567890', creditor_identifier: 'DE98ZZZ09999999999'
)
sdd.add_transaction(
  name: 'Debtor Corp.', iban: 'DE21500500009876543210', amount: 39.99,
  mandate_id: 'K-02-2011-12345', mandate_date_of_signature: '2011-01-25', sequence_type: 'RCUR',
  creditor_account: SEPA::CreditorAccount.new(
    name: 'Other Creditor', iban: 'NL08RABO0135742099', creditor_identifier: 'NL53ZZZ091734220000'
  )
)
```

## Addresses

`country_code` is always required. An address is then:

| Form | Content | Accepted by |
|---|---|---|
| Structured | `town_name`, plus any other field | All |
| Hybrid | `town_name`, plus any other field and up to 2 address lines | All except `:at` in `:v09`/`:v08` |
| Unstructured | `address_line1`, `address_line2` only | All except `:de`, `:at` and `:ch` credit transfers |

Exception: `:de` and `:at` in `:v03`/`:v02` and the old EPC schemas (`pain.001.002/003.03`, `pain.008.002/003.02`) only
take the unstructured form. The raw ISO profiles have no rule of their own.

The payer's address is required when one of the two banks is outside the EEA: IBAN in `AD`, `AL`, `CH`, `GB`, `GI`, `MC`,
`MD`, `ME`, `MK`, `RS`, `SM` or `VA`, except when both are in France or Monaco.

| Payment | Address | Refused without it |
|---|---|---|
| Direct debit | `debtor_address` | In every SEPA profile (EPC guide) |
| Credit transfer | `address` of the account | With `:fr` and `:es` (CFONB and AEB guides). Elsewhere, your bank may ask for it |

The EPC has postponed the end of unstructured addresses without a new date, but a bank can refuse them earlier: in France,
the CFONB had announced their end for 15 November 2026. Prefer the other forms.

```ruby
SEPA::Address.new(street_name: 'Rue de Rivoli', building_number: '1', post_code: '75001', town_name: 'Paris', country_code: 'FR')
SEPA::Address.new(address_line1: '1 rue de Rivoli', post_code: '75001', town_name: 'Paris', country_code: 'FR')
SEPA::Address.new(address_line1: '1 rue de Rivoli', address_line2: '75001 Paris', country_code: 'FR')
```

| Field | Max length |
|---|---|
| `street_name`, `town_name` | 140 (`:v13`/`:v12`), 70 and 35 before |
| `building_number`, `post_code` | 16 |
| `address_line1`, `address_line2`, `department`, `sub_department` | 70 |
| `country_sub_division` | 35 |
| `building_name`, `town_location_name`, `district_name` | 140 (`:v13`/`:v12`), 35 in `:v09`/`:v08`, absent before |
| `floor`, `room` | 70, from `:v09`/`:v08` |
| `post_box` | 16, from `:v09`/`:v08` |
| `care_of`, `unit_number` | 140 and 16, `:v13`/`:v12` only |

## Characters

Texts are converted to the characters the profile accepts:

| Profiles | Kept as is |
|---|---|
| EPC, CFONB, ES, BE, GB, SPS direct debits, old EPC schemas | `a-z A-Z 0-9 / - ? : ( ) . , ' +` and space |
| DK | The same, plus `Ä Ö Ü ä ö ü ß & * $ %` |
| AT | The same as EPC, plus umlauts, `ß & € @ _` and most ASCII punctuation |
| SPS credit transfers | ASCII, accented Latin letters and `€` |
| ISO | Everything |

The others are replaced (EPC217-08):

- accented and special Latin letters by their base letter: `é` → `e`, `ß` → `s`, `Œ` → `O`;
- Greek and Bulgarian letters by their Latin equivalent: `Θ` → `TH`, `Щ` → `SHT`;
- symbols and typography: `&` → `+`, `@` → `(at)`, `_` and `–` → `-`, `’` → `'`, `€` → `E`; quotes `« » “ ”` are removed;
- anything else by a dot.

References and identifiers (`reference`, `instruction`, `credit_transfer_mandate_id`, …) are always limited to the EPC
set, except in ISO profiles.

A text left empty by the conversion, or without any of its letters and digits (a Chinese name), is refused. Lengths are
checked after it. To cut a text yourself, convert it first:

```ruby
sct.profile.features.charset.text('Müller & Söhne')[0, 70] # => "Muller + Sohne"
```

## Instant credit transfers

`local_instrument: 'INST'` asks for an instant transfer, in every profile except the old EPC schemas.
`category_purpose: 'INST'` does not. With `:de` and `:es`, a message cannot mix instant and ordinary transfers: the DK and
AEB guides ask for one file each. Elsewhere, ask your bank.

```ruby
sct = SEPA::CreditTransfer.new(name: 'Acme Ltd', iban: 'FR7630006000011234567890189')
sct.add_transaction(name: 'Jane Doe', iban: 'DE21500500009876543210', amount: 50, local_instrument: 'INST')
```

## Switzerland

`country: :ch` writes SEPA payments and domestic ones, in CHF or EUR. Its direct debits follow the EPC guide, as SIX asks:
those in CHF (LSV+, BDD) are not supported. Liechtenstein uses the generic EPC profile.

| | SEPA payment | Domestic payment |
|---|---|---|
| `service_level` | `SEPA`, the default in EUR | `nil`, the default in CHF: **pass it for a domestic payment in EUR** |
| `currency` | `EUR` | `CHF` or `EUR` |
| `amount` | Up to 999,999,999.99 | Up to 9,999,999,999.99 |
| `charge_bearer` | `SLEV` or `SHAR` | Any |
| `local_instrument` | `INST` or `ITP` | `INST` or `ITP`, in `CHF` to a CH or LI IBAN only |

- **Banks**: your own bank needs no BIC, its clearing number (IID) is read from your CH or LI IBAN. `clearing_id` sets
  an IID explicitly instead of a `bic`, on the account or for the creditor of a domestic payment. It goes with a CH or
  LI IBAN only: identify a foreign bank by its `bic`, required for a creditor unless the payment is a SEPA one, and
  always required in `:v09` when your own account is a foreign one, even with an `agent_lei`.
- **QR-bill**: a QR-IBAN (IID 30000 to 31999) goes with a `QRR` reference of 27 digits, in a domestic payment only.
  It cannot be your own account. For a QR-bill in EUR, pass `service_level: nil`.
- **Creditor reference**: `SCOR`, the default and only other type. It must be an ISO 11649 reference (`RF…`) in a
  domestic payment to a CH or LI IBAN, or when `structured_remittance_issuer` is `ISO`.
- **Addresses**: structured or hybrid. Not every Swiss bank offers the hybrid form: ask yours first.

```ruby
sct = SEPA::CreditTransfer.new(country: :ch, name: 'Muster AG', iban: 'CH9300762011623852957')

sct.add_transaction(
  name: 'Robert Schneider AG', iban: 'CH4431999123000889012', currency: 'CHF', amount: 1949.75,
  structured_remittance_reference_type: 'QRR',
  structured_remittance_information: '210000000003139471430009017',
  creditor_address: SEPA::Address.new(post_code: '2501', town_name: 'Biel', country_code: 'CH')
)

sct.add_transaction(
  name: 'Lieferant AG', iban: 'CH5604835012345678009', amount: 80, service_level: nil, clearing_id: '4835',
  structured_remittance_information: 'RF18539007547034'
)
```

## Notes by country

What the gem leaves to you, because it depends on your bank or on your contract:

| Country | Note |
|---|---|
| Austria | `service_level: 'SDVA'` asks for a same-day transfer in `:v03` and `:v09`, if agreed with your bank. `debtor_agent_instruction: 'VoPOptIn'` or `'VoPOptOut'` chooses the verification of payee in `:v09`, if agreed with your bank. PSA ignores the addresses of `:v03` and `:v02` |
| Belgium | A `:v02` direct debit writes the creditor identifier in `InitgPty`, never your company number: ask your bank if it accepts that |
| Croatia | The national format (`scthr:` and `sddhr:` namespaces) is not written: ask your bank whether it takes the ISO one |
| Finland | Banks ask for the payer identifier of your contract: `debtor_identifier`, with `debtor_identifier_scheme: 'BANK'`. Nordea Corporate Access also requires your signer ID: `initiating_party_identifier`, with `initiating_party_scheme: 'CUST'` |
| France | One `regulatory_reportings` entry at most per transfer |
| Ireland | Bank of Ireland requires `initiating_party_identifier` in a credit transfer: the SEPA equivalent of your OIN, not the OIN itself |
| Italy | The CBI format is not written: only some banks take the ISO one |
| Monaco | Use `country: :fr`: the CFONB guide covers it |
| Netherlands | A payment reference (_betalingskenmerk_) takes `structured_remittance_issuer: 'CUR'` and its digits, without spaces |
| Slovakia | KB SK requires payment symbols in the reference of a direct debit (`/VS…/SS…/KS…`). It starts with a `/`, which is refused: use a [custom profile](#custom-profiles) without `Rules::References` |
| Spain | `local_instrument: 'SDCL'` asks for a same-day transfer, if agreed with your bank. `initiating_party_identifier` is your NIF and suffix, 12 characters, unless agreed otherwise. An `RF…` reference takes `structured_remittance_issuer: 'ISO'` |
| United Kingdom | In GBP, `service_level` selects the scheme: `URGP` or `SDVA` for CHAPS, depending on the bank; `NURG` for a Faster Payment at Danske Bank, for Bacs at Nordea, which also applies it by default. HSBC requires a code. Faster Payments at Nordea need `URNS` on each transaction, which is not supported. Accounts need an IBAN, not a sort code: this rules out Bacs and Faster Payments at HSBC, and domestic payments at NatWest and RBS. Their international payments, SEPA included, require the payment type `04`: `debtor_agent_instruction: '04'` in `:v09`, `category_purpose: '04'` in `:v03` |

## Remittance information

Either a free text, `remittance_information`, or a structured block:

| Attribute | Notes |
|---|---|
| `structured_remittance_information` | Creditor reference, max 35 characters |
| `structured_remittance_reference_type` | `SCOR` (default), another ISO code (`RADM`, `RPIN`, `FXDR`, `DISP`, `PUOR`) or a proprietary type such as `QRR`, in uppercase |
| `structured_remittance_issuer` | Issuer of the reference, max 35 characters |
| `additional_remittance_information` | Array of up to 3 texts of 140 characters |

With `:be`, a structured communication (OGM-VCS) takes the issuer `BBA` and its 12 digits, without `+` nor `/`; its check
digits are verified. In a `:v08`/`:v12` direct debit, a structured reference needs an issuer, `BBA` or `ISO`.

```ruby
sct = SEPA::CreditTransfer.new(country: :be, name: 'Acme SA', iban: 'BE68539007547034')
sct.add_transaction(
  name: 'Creditor NV', iban: 'BE71096123456769', amount: 10,
  structured_remittance_information: '010806817183', # +++010/8068/17183+++
  structured_remittance_issuer: 'BBA'
)
```

## Mandate amendments

To declare what changed since the last collection of a mandate:

| Attribute | When |
|---|---|
| `original_mandate_id` | The mandate reference changed |
| `original_debtor_account` | The debtor's IBAN changed, within the same bank |
| `same_mandate_new_debtor_agent: true` | The debtor changed bank (`SMNDA`); cannot be combined with `original_debtor_account` |
| `original_creditor_account` | Your name or identifier changed: `SEPA::CreditorAccount` with the former `name` and/or `creditor_identifier`, optionally `address` and `contact_details`, nothing else |

```ruby
sdd.add_transaction(
  name: 'Debtor Corp.', iban: 'DE21500500009876543210', amount: 39.99,
  mandate_id: 'NEW-1', mandate_date_of_signature: '2011-01-25', sequence_type: 'RCUR',
  original_mandate_id: 'OLD-1',
  original_creditor_account: SEPA::CreditorAccount.new(name: 'Former Creditor')
)
```

## Contact details

For your account (`contact_details`) and the other party (`creditor_contact_details`, `debtor_contact_details`).

| Field | Max length |
|---|---|
| `name_prefix` | `DOCT`, `MADM`, `MISS`, `MIST`, or `MIKS` from `:v09`/`:v08` |
| `name` | 140 |
| `phone_number`, `mobile_number`, `fax_number` | 30 after the prefix, as `+33-123456789` |
| `email_address` | 2048, 256 in `:v13`/`:v12` |
| `email_purpose`, `job_title`, `responsibility` | 35, from `:v09`/`:v08` |
| `department` | 70, from `:v09`/`:v08` |
| `other_contacts` | From `:v09`/`:v08`: array of `{ channel_type:, id: }`, max 4 and 128 |
| `preferred_method` | From `:v09`/`:v08`: `LETT`, `MAIL`, `PHON`, `FAXX`, `CELL`, or `ONLI` in `:v13`/`:v12` |
| `url_address` | 2048, `:v13`/`:v12` only |

```ruby
SEPA::ContactDetails.new(
  name: 'Jane Smith', phone_number: '+49-301234567', email_address: 'jane@example.com',
  other_contacts: [{ channel_type: 'TELE', id: '+49-301234569' }], preferred_method: 'MAIL'
)
```

## Instructions for the banks

| Attribute | For | Notes |
|---|---|---|
| `debtor_agent_instruction` | Your bank, whole batch | Max 140 characters, from `:v09` |
| `instruction_for_debtor_agent` | Your bank, one transaction | Max 140 characters |
| `instruction_for_debtor_agent_code` | Same | Max 4 characters, `:v13` only |
| `instructions_for_creditor_agent` | The creditor's bank | Array of `{ code:, instruction_info: }`. Codes: `CHQB`, `HOLD`, `PHOB`, `TELB`, or any code of 4 characters in `:v13` |

## Regulatory reporting

`regulatory_reportings` is an array of up to 10 hashes.

| Key | Notes |
|---|---|
| `indicator` | `CRED`, `DEBT` or `BOTH`, required in `:v13` |
| `authority` | `{ name:, country: }`, max 140 characters and a 2-letter code |
| `details[].type` | Max 35 characters, a code of 4 characters in `:v13` |
| `details[].type_proprietary` | `:v13` only, max 35 characters, instead of `type` |
| `details[].date` | Same types as the other [dates](#transactions) |
| `details[].country` | 2-letter code |
| `details[].code` | Max 10 characters |
| `details[].amount` | `{ value:, currency: }`, up to 5 decimals: a `Float` is rounded to them, a `BigDecimal` with more is refused |
| `details[].information` | Array of texts, max 35 characters each |

```ruby
sct = SEPA::CreditTransfer.new(name: 'Acme Ltd', iban: 'FR7630006000011234567890189')
sct.add_transaction(
  name: 'Creditor AG', iban: 'DE37112589611964645802', amount: 1500.50,
  regulatory_reportings: [{
    indicator: 'CRED',
    authority: { name: 'Banque de France', country: 'FR' },
    details: [{ type: 'TAX', date: Date.new(2026, 1, 1), code: 'ABC', information: ['Tax transfer Q1 2026'] }]
  }]
)
```

## Rules by profile

| Profiles | Credit transfer | Direct debit |
|---|---|---|
| EPC, CFONB, DK, AT, ES, BE, old EPC schemas | `EUR`, service level `SEPA`, charge bearer `SLEV`, no instrument or `INST` (except in the old EPC schemas), up to 999,999,999.99. Also service level `SDVA` without instrument in AT `:v03`/`:v09`, and instrument `SDCL` in ES | `EUR`, `CORE` or `B2B`, charge bearer `SLEV`, no priority, up to 999,999,999.99 |
| GB | The same in EUR; in GBP, service level `URGP`, `SDVA`, `NURG` or none, no instrument | The same |
| SPS | See [Switzerland](#switzerland) | The same |
| ISO | None: only what the XSD checks | None. Also accepts `COR1` (deprecated) and, in `:v08`/`:v12`, the sequence type `RPRE` |

The payer's address can also be [required](#addresses).

`message_identification`, `reference`, `instruction`, the mandate references and the identifiers of an account cannot
start or end with `/`, nor contain `//` (EPC230-15), except in the ISO profiles.

The gem does not check these rules of the EPC and SIX guides: a single identifier for the sender of the file, `SCOR` as
the only ISO reference code, 140 characters for a whole structured remittance block, tags included, and the optional
fields SIX forbids in some payment types.

## Fields by version and profile

A field the schema does not have raises `SEPA::SchemaValidationError`. National schemas are narrower than ISO:

| Field | From version | Refused by |
|---|---|---|
| `agent_lei` | `:v09`/`:v08` | DK, AT |
| `initiating_party_lei` | `:v09`/`:v08` | |
| `uetr` | `:v09`/`:v08` | DK |
| `debtor_agent_instruction` | `:v09` | DK |
| `instruction_for_debtor_agent`, `instructions_for_creditor_agent`, `regulatory_reportings` | All | DK, AT |
| `additional_remittance_information`, reference types other than `SCOR` | All | DK, AT |
| `category_purpose` and `purpose_code` outside the lists of the Austrian schemas, such as `category_purpose: 'INST'` | All | AT |
| `clearing_id` | All | All, except ISO and SPS credit transfers |
| Contact details | All | DK, AT, SPS credit transfers in `:v09` |
| `address` of the account | All | AT in `:v09`/`:v08`; AT and DK in `:v03`/`:v02` take the unstructured form only |
| `initiating_party_scheme` other than `BANK` | All | AT credit transfers in `:v03` and `:v09` |
| Initiation source, `credit_transfer_mandate_*`, `instruction_for_debtor_agent_code` | `:v13` | |

DK and AT have no `:v13`/`:v12` schema of their own: these versions use the ISO one and accept every field except
`clearing_id`. The old EPC schemas refuse all of these fields except the unstructured form of `address`, `purpose_code`
and, in credit transfers, `category_purpose` and `initiating_party_scheme`. In AT `:v03`/`:v02` and `:v09`/`:v08`, only
one of the `initiating_party_*` identifiers is allowed: it is written instead of your name in `InitgPty`.

## Errors

These errors inherit from `SEPA::Error`. A misuse of the API (unknown profile, malformed `message_identification=` or
`creation_date_time=`, …) raises an `ArgumentError`, and an unknown attribute an `ActiveModel::UnknownAttributeError`.

| Error | Raised by | When |
|---|---|---|
| `SEPA::ValidationError` | `add_transaction`, `to_xml` | A value is invalid or breaks a rule of the profile |
| `SEPA::ValidationError` | `new` and any setter | A boolean, a collection or an object is given as a text, a number or a date |
| `SEPA::SchemaValidationError` | `to_xml` | The XSD refuses the file |
| `SEPA::Error` | `to_xml` | The XSD is missing: the message names the [companion gem](README.md#installation) to add |
| `SEPA::UnknownCountryError`, `SEPA::UnsupportedVersionError` | `new` | Wrong `country:` or `version:` |

A broken rule names the profile, the field and the values it expects:

```ruby
begin
  sct.add_transaction(name: 'Creditor AG', iban: 'DE37112589611964645802', amount: 10, currency: 'CHF')
rescue SEPA::ValidationError => e
  e.message # => "[epc.sct.13] currency \"CHF\" is not allowed, expected \"EUR\""
end
```

`valid?` on a message checks its values and the rules of the profile, with the details in `errors`. It does not run the
XSD: only `to_xml` does.

A schema error names the transactions at fault: all those of the payment block when the field belongs to the block, such
as `debtor_agent_instruction`, and none when it belongs to the header of the file. Its `message` also gives the number of
the transaction, useful without a `reference`: number 3 is `sct.transactions[2]`. It hides values of 20 characters or
more, except these references, and `validation_errors` hides nothing. Both can hold personal data, such as a short name:
think twice before you log them.

```ruby
sct = SEPA::CreditTransfer.new(version: :v09, name: 'Acme Ltd', iban: 'FR7630006000011234567890189')
sct.add_transaction(
  name: 'Creditor AG', iban: 'DE37112589611964645802', amount: 10, reference: 'INV-124',
  creditor_address: SEPA::Address.new(town_name: 'A town name longer than 35 characters', country_code: 'DE')
)
begin
  sct.to_xml
rescue SEPA::SchemaValidationError => e
  e.transaction_references # => ["INV-124"]
end
```

## Custom profiles

`SEPA::Profile#with` derives a profile from another one. `features:` is merged, any other field is replaced.

A validator is any object that answers `validate(record, profile)` and refuses a record by raising
`SEPA::ValidationError` or by adding to `record.errors`. It is called by `add_transaction` with the transaction, frozen,
then by `valid?` and `to_xml` with the message. `SEPA::Rules` holds the ones of the gem: `Payment`, `PostalAddress`,
`PayerAddress`, `References`, `BicOnly`, `SingleInitiatingParty`, `SeparateInstant`, `Swiss`, `BelgianReference`, and the EPC sets
`SEPA_TRANSFER`, `SEPA_TRANSFER_WITH_TOWN`, `SEPA_COLLECTION` and `SEPA_COLLECTION_WITH_TOWN`.

```ruby
class ReferenceRequired
  def validate(record, profile)
    return unless record.is_a?(SEPA::Transaction) && record.reference == 'NOTPROVIDED'

    raise SEPA::ValidationError, "[#{profile.id}] reference is required"
  end
end

MY_BANK = SEPA::Profiles::CFONB::SCT_09.with(
  id: 'my_bank.sct.09',
  features: { charset: SEPA::Charset::SPS },
  validators: [*SEPA::Profiles::CFONB::SCT_09.validators, ReferenceRequired.new]
)

SEPA::CreditTransfer.new(profile: MY_BANK, name: 'Société Générale', iban: 'FR7630006000011234567890189')
```

`Payment` takes one hash per scheme, and a transaction must fit one of them:

```ruby
SEPA::Rules::Payment.new(
  SEPA::Rules::Payment::SEPA_TRANSFER,
  { currency: %w[USD], service_level: [nil], charge_bearer: %w[SHAR DEBT] }
)
```

A profile with its own XSD sets `xsd_path:`, relative to a directory declared with `SEPA.register_schema_root(path)`.

## Validators

```ruby
class BankAccount
  include ActiveModel::Model
  attr_accessor :iban, :bic, :bank_lei, :creditor_identifier, :mandate_id

  validates_with SEPA::IBANValidator
  validates_with SEPA::BICValidator
  validates_with SEPA::LEIValidator, field_name: :bank_lei
  validates_with SEPA::CreditorIdentifierValidator
  validates_with SEPA::MandateIdentifierValidator
end
```

Each one reads the attribute of the same name (`:lei` for the LEI) unless `field_name:` is given.

## Upgrading from 2.x

| Change in 3.0 | What to do |
|---|---|
| Ruby 3.3 and Nokogiri 1.17 are required | Upgrade them |
| `requested_date` defaults to today or tomorrow instead of 1999-01-01, now refused | Drop 1999-01-01, pass a real date or none |
| `category_purpose: 'INST'` was documented for instant transfers | Use `local_instrument: 'INST'` |
| A transaction is frozen once added, and so are `transactions` and `grouped_transactions` | Set everything in `add_transaction` |
| The account is checked against the profile in `to_xml`, no longer in `new` | Rescue `SEPA::ValidationError` there |
| What the schema refuses (a field it lacks, an address form it does not take, a missing BIC in the old EPC schemas, a wrong length or code in an address, a contact, an instruction for the creditor's bank or a regulatory report) fails in `to_xml`, not in `add_transaction` | Rescue `SEPA::SchemaValidationError` too, or `SEPA::Error` |
| `service_level: nil` is kept in EUR, no longer replaced by `SEPA`, and refused by the SEPA profiles | Omit it, or pass `SEPA` |
| A blank text counts as `nil`: a blank `remittance_information` is left out of the file instead of being refused | Check it before, if it is required |
| `original_creditor_account` with an IBAN, a BIC or a LEI, which were ignored, is refused | Keep the former name and identifier |
| References and identifiers with a leading, trailing or double `/` are refused, `message_identification`, `initiating_party_identifier` and mandate references included | Rename them. If your bank accepts them in mandates already signed, use a [custom profile](#custom-profiles) without `Rules::References` |
| Without the [payer's address](#addresses), a direct debit is refused when one of the two banks is outside the EEA, and so is a credit transfer with `:fr` and `:es` | Set `debtor_address`, or the `address` of your account |
| `:es` refuses instant and ordinary transfers in one message | Write one file each |
| `:be` refuses an invalid `BBA` reference and, in a direct debit, a [structured reference](#remittance-information) without the issuer `BBA` or `ISO` | Pass the 12 digits, and `structured_remittance_issuer` |
| `SEPA::Profiles::NL` is gone: it added a rule no Dutch guide has | Use `country: :nl`, or `SEPA::Profiles::EPC` |
| An `initiating_party_scheme` that is an ISO code, such as `BANK` or `SREN`, is written in `Cd` instead of `Prtry`, and refused in lowercase; `SIREN` does not change | Check that your bank reads it there |
| `ChrgBr` defaults to `SLEV` with the `SEPA` service level only, no longer with `URGP` | Pass `charge_bearer`, if your bank wants it |
| Structured and hybrid addresses need a town, a country alone is refused | Set `town_name`, or `address_line1` where only the [unstructured form](#addresses) is accepted |
| `\|` is refused in `message_identification`, `creation_date_time` must be a full ISO 8601 date and time | Pass a `Time` |
| `initiation_source_provider` alone is refused | Set `initiation_source_name` too |
| `same_mandate_new_debtor_agent` only takes `true`, `false` or `nil` | Convert `'1'` or `'true'` yourself |
| A lowercase `structured_remittance_reference_type`, such as `scor`, which `:v13` and `:v12` let through, is refused | Pass `SCOR` |
| Payments in different currencies get one payment block each | Nothing, unless you count the blocks |
| A message cannot be copied with `dup` or `clone`: both would have sent the same payments | Build another message |
| Unknown characters become `.` instead of being removed | Clean them up before, if you mind |
| A text the character set empties, such as `«»`, or whose letters and digits are all unknown, such as `王小明`, is refused | Pass `nil` or a real text |
| `:ch` direct debits use the EPC characters: `Müller` becomes `Muller` | Nothing |
| In a direct debit, `InitgPty` holds the creditor identifier only without an `initiating_party_*`, and never with `:fr`, nor with `:at` in `:v02`/`:v08` | Nothing, `CdtrSchmeId` always holds it |
| A boolean, a collection or an object given as a text, a number or a date is refused in `new` and in the setters | Pass a `String`, or `nil` instead of `false` |
| `agent_lei` of the creditor's bank without its `bic` is refused in credit transfers, except in the ISO and SPS profiles | Set the `bic`, or drop the LEI |
| `SEPA::DebtorAddress` and `SEPA::CreditorAddress`, which added nothing, are gone | Use `SEPA::Address` |
| In a direct debit, `address` or `agent_lei` of the message account is refused when every transaction has its own `creditor_account` | Set them on these accounts |
| `SMNDA` is written in `OrgnlDbtrAcct` and cannot be combined with `original_debtor_account` | Set only one of them |
| Custom profiles: `capabilities`, `supports?`, `accepts?`, `extras`, `aliases:` and `Builders::Context#group` are gone | Remove them, the XSD does this work. To refuse a field your XSD allows, add a [validator](#custom-profiles) |
| `ProfileFeatures#merge` and `#[]` are gone | Use `with` and the method of the feature: `features.charset` |
| Custom profiles: `accept_transaction`, `min_amount`, `requires_bic` and the address flags are gone | Add a validator, see [Custom profiles](#custom-profiles) |
| `Profile#with` replaces `validators:` and the stages instead of merging them | Pass the full array: `[*profile.validators, mine]` |
| Custom validators receive a frozen transaction, and also the message in `valid?` and `to_xml` | Do not modify the record, start with `return unless record.is_a?(SEPA::Transaction)` |
| Custom profiles: the builders duplicated in `Builders::CreditTransfer` and `Builders::DirectDebit` are gone | Use `SEPA::Builders::GroupHeader` and `SEPA::Builders::Transaction` |
| A reference type or issuer without `structured_remittance_information`, and unknown keys in nested hashes, are refused | Remove them, they were ignored |
| `:ch`: a QR-IBAN without a `QRR` reference, an invalid `SCOR` reference in a domestic payment and any other reference type are refused | Fix the reference, see [Switzerland](#switzerland) |
| `:ch`: the `bic` of a foreign creditor is required, except in a SEPA payment | Set it |
| `:ch`: `service_level: 'SEPA'` is refused in CHF | Omit it |
| `:ch`: a `QRR` reference is refused in a SEPA payment, the default in EUR | Pass `service_level: nil` for a QR-bill in EUR |
| `:ch`: a QR-IBAN is refused as your own account | Use the ordinary IBAN of the account |
| `SEPA::BICValidator::V03_REGEX` and `V09_REGEX` are gone | Use `REGEX` |
