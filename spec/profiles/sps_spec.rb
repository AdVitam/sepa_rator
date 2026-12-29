# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Profiles::SPS do
  let(:profile) { described_class::SCT_09 }
  let(:iban) { 'CH9300762011623852957' }
  let(:qr_iban) { 'CH4431999123000889012' }
  let(:qr_reference) { '210000000003139471430009017' }
  let(:domestic) { { currency: 'CHF', service_level: nil, bic: nil, iban: iban } }

  def transfer(attributes, account = {}, profile: self.profile)
    build_ct(profile, account) { |sct| sct.add_transaction(credit_transfer_transaction(attributes)) }
  end

  describe 'payment types' do
    it 'accepts domestic payments in CHF and EUR, up to 9 999 999 999.99, with any charge bearer' do
      %w[CHF EUR].product([nil, 'DEBT', 'CRED', 'SHAR', 'SLEV']).each do |currency, charge_bearer|
        xml = transfer({ **domestic, currency: currency, charge_bearer: charge_bearer, amount: '9999999999.99' }).to_xml

        expect(xml).to validate_against(profile.xsd_path)
      end
    end

    it 'accepts a SEPA payment in EUR with SLEV or SHAR' do
      %w[SLEV SHAR].each { |bearer| expect(transfer({ charge_bearer: bearer }).to_xml).to validate_against(profile.xsd_path) }
      expect { transfer({ charge_bearer: 'DEBT' }) }.to raise_error(SEPA::ValidationError, /charge_bearer "DEBT"/)
    end

    it 'writes one payment block per currency' do
      sct = transfer({ **domestic, amount: 100 })
      sct.add_transaction(credit_transfer_transaction(**domestic, currency: 'EUR', amount: 80))
      xml = sct.to_xml

      expect(xml).to have_xml('//PmtInf[1]/CtrlSum', '100.00')
      expect(xml).to have_xml('//PmtInf[2]/CtrlSum', '80.00')
    end

    it 'rejects the SEPA service level in CHF' do
      expect { transfer({ **domestic, service_level: 'SEPA' }) }.to raise_error(SEPA::ValidationError, /service_level "SEPA"/)
    end

    it 'rejects other currencies and larger amounts' do
      expect { transfer({ **domestic, currency: 'GBP' }) }.to raise_error(SEPA::ValidationError, /currency "GBP" is not allowed, expected "EUR" or "CHF"/)
      expect { transfer({ **domestic, amount: '10000000000' }) }.to raise_error(SEPA::ValidationError, /amount/)
    end

    it 'accepts CHF without a BIC in every version' do
      [described_class::SCT_03, described_class::SCT_13].each do |profile|
        expect(transfer(domestic, profile: profile).to_xml).to validate_against(profile.xsd_path)
      end
    end
  end

  describe 'QR reference' do
    let(:qr_payment) do
      { **domestic, iban: qr_iban, remittance_information: nil,
                    structured_remittance_information: qr_reference, structured_remittance_reference_type: 'QRR' }
    end

    it 'goes in Prtry with a QR-IBAN' do
      xml = transfer(qr_payment).to_xml

      expect(xml).to validate_against(profile.xsd_path)
      expect(xml).to have_xml('//CdtrRefInf/Tp/CdOrPrtry/Prtry', 'QRR')
      expect(xml).to have_xml('//CdtrRefInf/Ref', qr_reference)
    end

    it 'accepts 0 as the check digit' do
      expect { transfer({ **qr_payment, structured_remittance_information: '0' * 27 }) }.not_to raise_error
    end

    it 'requires a QR-IBAN' do
      expect { transfer({ **qr_payment, iban: iban }) }.to raise_error(SEPA::ValidationError, /requires a QR-IBAN/)
    end

    it 'checks the length and the check digit' do
      ['210000000003139471430009018', '0' * 26, 'RF18539007547034'].each do |reference|
        expect { transfer({ **qr_payment, structured_remittance_information: reference }) }
          .to raise_error(SEPA::ValidationError, /not a valid QR reference/)
      end
    end

    it 'is not allowed in a SEPA payment' do
      expect { transfer({ **qr_payment, currency: 'EUR', service_level: 'SEPA' }) }
        .to raise_error(SEPA::ValidationError, /not allowed in a SEPA payment/)
    end

    it 'covers the bank codes 30000 to 31999, Liechtenstein included' do
      ibans = { 'CH30000' => true, 'CH31999' => true, 'LI30808' => true, 'CH29999' => false, 'CH32000' => false, 'DE30000' => false }
      ibans.each { |code, expected| expect(SEPA::Rules::Swiss.qr_iban?("#{code[0, 2]}00#{code[2..]}000000000000")).to be(expected) }
    end

    it 'is required by a QR-IBAN' do
      expect { transfer({ **domestic, iban: qr_iban }) }.to raise_error(SEPA::ValidationError, /iban is a QR-IBAN/)
      expect { transfer({ **qr_payment, structured_remittance_information: 'RF18539007547034', structured_remittance_reference_type: 'SCOR' }) }
        .to raise_error(SEPA::ValidationError, /iban is a QR-IBAN/)
    end

    it 'leaves a creditor reference (SCOR) to ordinary IBANs' do
      xml = transfer({ **qr_payment, iban: iban, structured_remittance_information: 'RF18539007547034', structured_remittance_reference_type: 'SCOR' }).to_xml

      expect(xml).to validate_against(profile.xsd_path)
      expect(xml).to have_xml('//CdtrRefInf/Tp/CdOrPrtry/Cd', 'SCOR')
    end
  end

  describe 'creditor reference' do
    let(:payment) { { **domestic, remittance_information: nil } }

    it 'is checked in a domestic payment, and in a SEPA one when issued by ISO' do
      ['RF19539007547034', 'FOO 12/3'].each do |reference|
        attributes = { structured_remittance_information: reference }

        expect { transfer({ **payment, **attributes }) }.to raise_error(SEPA::ValidationError, /not a valid creditor reference/)
        expect { transfer({ remittance_information: nil, structured_remittance_issuer: 'ISO', **attributes }) }
          .to raise_error(SEPA::ValidationError, /not a valid creditor reference/)
        [{}, { iban: iban }].each do |creditor|
          expect { transfer({ remittance_information: nil, **attributes, **creditor }) }.not_to raise_error
        end
      end
    end

    it 'has at most 25 characters' do
      expect(transfer({ **payment, structured_remittance_information: 'RF48111111111111111111111' }).to_xml).to have_xml('//CdtrRefInf/Ref', 'RF48111111111111111111111')
      expect { transfer({ **payment, structured_remittance_information: 'RF291111111111111111111111' }) }
        .to raise_error(SEPA::ValidationError, /not a valid creditor reference/)
    end

    it 'is checked abroad when issued by ISO only' do
      attributes = { **payment, iban: SEPA::TestData::CT_TX_IBAN, bic: SEPA::TestData::CT_TX_BIC, structured_remittance_information: 'FOO1' }

      expect(transfer(attributes).to_xml).to have_xml('//CdtrRefInf/Ref', 'FOO1')
      expect { transfer({ **attributes, structured_remittance_issuer: 'ISO' }) }
        .to raise_error(SEPA::ValidationError, /not a valid creditor reference/)
    end

    it 'has no other type than SCOR and QRR' do
      attributes = { structured_remittance_information: 'ABC123' }

      %w[RADM IPI].each do |type|
        expect { transfer({ **payment, **attributes, structured_remittance_reference_type: type }) }
          .to raise_error(SEPA::ValidationError, /structured_remittance_reference_type "#{type}" is not allowed/)
      end
    end
  end

  it 'rejects a QR-IBAN as the debtor account' do
    expect { transfer(domestic, { iban: qr_iban }).to_xml }.to raise_error(SEPA::ValidationError, /account\.iban must not be a QR-IBAN/)
    expect(SEPA::CreditTransfer.new(country: :ch, name: 'Debtor')).not_to be_valid
  end

  describe 'agents without a BIC' do
    it 'derives the debtor bank code from its CH/LI IBAN' do
      xml = transfer(domestic, { iban: iban, bic: nil }).to_xml

      expect(xml).to validate_against(profile.xsd_path)
      expect(xml).to have_xml('//DbtrAgt/FinInstnId/ClrSysMmbId/ClrSysId/Cd', 'CHBCC')
      expect(xml).to have_xml('//DbtrAgt/FinInstnId/ClrSysMmbId/MmbId', '00762')
    end

    it 'writes an explicit clearing_id for either agent' do
      xml = transfer({ **domestic, clearing_id: '9000' }, { iban: iban, bic: nil, clearing_id: '762' }).to_xml

      expect(xml).to validate_against(profile.xsd_path)
      expect(xml).to have_xml('//DbtrAgt/FinInstnId/ClrSysMmbId/MmbId', '762')
      expect(xml).to have_xml('//CdtrAgt/FinInstnId/ClrSysMmbId/MmbId', '9000')
    end
  end

  it 'keeps the Swiss clearing_id for CH and LI accounts' do
    foreign = { **domestic, iban: SEPA::TestData::CT_TX_IBAN, clearing_id: '50050000' }

    %w[CHF EUR].each do |currency|
      expect { transfer({ **foreign, currency: currency }) }.to raise_error(SEPA::ValidationError, /\] clearing_id is a Swiss bank code/)
    end
    expect { transfer({ **domestic, iban: 'LI21088100002324013AA', clearing_id: '8810' }) }.not_to raise_error
    expect { transfer(domestic, { bic: nil, clearing_id: '50050000' }).to_xml }
      .to raise_error(SEPA::ValidationError, /account\.clearing_id is a Swiss bank code/)
  end

  it 'requires the BIC of a foreign bank, except in a SEPA payment' do
    foreign = { iban: SEPA::TestData::CT_TX_IBAN, bic: nil }

    expect { transfer({ **domestic, **foreign }) }.to raise_error(SEPA::ValidationError, /bic is required for an iban other than CH or LI/)
    expect(transfer(foreign).to_xml).to validate_against(profile.xsd_path)
  end

  it 'rejects the clearing_id of a creditor in a SEPA payment' do
    expect { transfer({ iban: iban, bic: nil, clearing_id: '762' }) }.to raise_error(SEPA::ValidationError, /clearing_id "762" is not allowed/)
  end

  it 'rejects a BIC with a clearing_id' do
    expect { transfer({ **domestic, bic: 'POFICHBEXXX', clearing_id: '9000' }) }
      .to raise_error(SEPA::ValidationError, /bic and clearing_id are mutually exclusive/)
    expect { transfer(domestic, { iban: iban, bic: 'POFICHBEXXX', clearing_id: '762' }).to_xml }
      .to raise_error(SEPA::ValidationError, /account\.bic and account\.clearing_id/)
  end

  it 'writes an instant payment, in CHF to a CH or LI IBAN only' do
    %w[INST ITP].each do |local_instrument|
      xml = transfer({ **domestic, local_instrument: local_instrument }).to_xml

      expect(xml).to validate_against(profile.xsd_path)
      expect(xml).to have_xml('//PmtTpInf/LclInstrm/Cd', local_instrument)
    end
    expect { transfer({ **domestic, currency: 'EUR', local_instrument: 'INST' }) }
      .to raise_error(SEPA::ValidationError, /local_instrument "INST" is not allowed/)
    expect { transfer({ **domestic, iban: SEPA::TestData::CT_TX_IBAN, local_instrument: 'INST' }) }
      .to raise_error(SEPA::ValidationError, /local_instrument "INST" in CHF requires a CH or LI iban/)
  end

  it 'rejects an address without a country code' do
    address = SEPA::Address.new(street_name: 'Musterstrasse', post_code: '1234', town_name: 'Musterstadt')

    expect { transfer({ **domestic, creditor_address: address }) }.to raise_error(SEPA::ValidationError, /[Cc]ountry code/)
    expect { transfer(domestic, { address: address }).to_xml }.to raise_error(SEPA::ValidationError, /[Cc]ountry code/)
  end
end
