# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Profiles::GB do
  def transfer(attributes, profile = described_class::SCT_09)
    build_ct(profile) { |sct| sct.add_transaction(credit_transfer_transaction(attributes)) }
  end

  describe 'GBP' do
    [{ service_level: nil }, { service_level: 'URGP' }, { service_level: 'SDVA' }, { service_level: 'NURG' },
     { service_level: 'URNS' }, { service_level: nil, charge_bearer: 'SHAR' },
     { service_level: nil, charge_bearer: 'DEBT' }, { service_level: nil, charge_bearer: 'CRED' },
     { service_level: nil, amount: '1000000000.00' }].each do |attributes|
      it "accepts #{attributes}" do
        [described_class::SCT_03, described_class::SCT_09, described_class::SCT_13].each do |profile|
          expect(transfer({ currency: 'GBP', **attributes }, profile).to_xml).to validate_against(profile.xsd_path)
        end
      end
    end

    it 'rejects the SEPA service level and unknown ones' do
      %w[SEPA PRPT].each do |service_level|
        expect { transfer(currency: 'GBP', service_level: service_level) }
          .to raise_error(SEPA::ValidationError, /service_level "#{service_level}" is not allowed, expected nil or "URGP" or "SDVA" or "NURG" or "URNS"/)
      end
    end

    it 'rejects a national bank code' do
      payment = { currency: 'GBP', service_level: nil, bic: nil }
      message = build_ct(described_class::SCT_09, clearing_id: '200000') { |sct| sct.add_transaction(credit_transfer_transaction(payment)) }

      expect { transfer({ **payment, clearing_id: '200000' }) }.to raise_error(SEPA::ValidationError, /clearing_id "200000" is not allowed/)
      expect { message.to_xml }.to raise_error(SEPA::ValidationError, /account\.clearing_id is not allowed/)
    end

    it 'has no instant variant' do
      expect { transfer(currency: 'GBP', service_level: nil, local_instrument: 'INST') }
        .to raise_error(SEPA::ValidationError, /local_instrument "INST" is not allowed/)
    end
  end

  describe 'SEPA (EUR)' do
    it 'accepts a SEPA transfer, instant included' do
      expect(transfer(local_instrument: 'INST').to_xml).to validate_against('pain.001.001.09.xsd')
    end

    it 'rejects anything else' do
      expect { transfer(service_level: 'URGP') }.to raise_error(SEPA::ValidationError, /service_level/)
      expect { transfer(charge_bearer: 'SHAR') }.to raise_error(SEPA::ValidationError, /charge_bearer/)
    end
  end

  it 'rejects other currencies' do
    %w[CHF USD].each do |currency|
      expect { transfer(currency: currency) }.to raise_error(SEPA::ValidationError, /currency "#{currency}" is not allowed, expected "EUR" or "GBP"/)
    end
  end

  it 'rejects GBP direct debits (Bacs)' do
    sdd = direct_debit_message(profile: described_class::SDD_08)

    expect { sdd.add_transaction(direct_debit_transaction(currency: 'GBP')) }.to raise_error(SEPA::ValidationError, /currency "GBP"/)
  end
end
