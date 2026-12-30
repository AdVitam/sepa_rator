# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Profiles do
  def iso_xsds
    { 'sct.03' => 'iso/pain.001.001.03.xsd', 'sct.09' => 'iso/pain.001.001.09.xsd', 'sct.13' => 'iso/pain.001.001.13.xsd',
      'sdd.02' => 'iso/pain.008.001.02.xsd', 'sdd.08' => 'iso/pain.008.001.08.xsd', 'sdd.12' => 'iso/pain.008.001.12.xsd' }
  end

  def national_xsds
    { 'dk.sct.03.gbic3' => 'dk/pain.001.001.03_GBIC_3.xsd', 'dk.sct.09.gbic5' => 'dk/pain.001.001.09_GBIC_5.xsd',
      'dk.sdd.02.gbic3' => 'dk/pain.008.001.02_GBIC_3.xsd', 'dk.sdd.08.gbic5' => 'dk/pain.008.001.08_GBIC_5.xsd',
      'at.sct.03' => 'at/pain.001.001.03.at.004.xsd', 'at.sct.09' => 'at/pain.001.001.09.at.005.xsd',
      'at.sdd.02' => 'at/pain.008.001.02.at.004.xsd', 'at.sdd.08' => 'at/pain.008.001.08.at.004.xsd',
      'sps.sct.09' => 'sps/pain.001.001.09.ch.03.xsd' }
  end

  def address(kind)
    { structured: { street_name: 'Hauptstrasse', building_number: '1', post_code: '10115', town_name: 'Berlin' },
      hybrid: { post_code: '10115', town_name: 'Berlin', address_line1: 'Hauptstrasse 1', address_line2: 'Hinterhof' },
      unstructured: { address_line1: 'Hauptstrasse 1', address_line2: '10115 Berlin' },
      without_town: { street_name: 'Hauptstrasse' } }.fetch(kind).merge(country_code: 'DE')
  end

  # 'José García & Co.' once fitted to each character set.
  def fitted_name(charset)
    { SEPA::Charset::ISO => 'José García & Co.', SEPA::Charset::SPS => 'José García & Co.',
      SEPA::Charset::EPC => 'Jose Garcia + Co.', SEPA::Charset::DK => 'Jose Garcia & Co.',
      SEPA::Charset::AT => 'Jose Garcia & Co.' }.fetch(charset)
  end

  def counterparty_name(profile)
    profile.family == :credit_transfer ? '//CdtTrfTxInf/Cdtr/Nm' : '//DrctDbtTxInf/Dbtr/Nm'
  end

  def message_with(profile, address_kind)
    if profile.family == :credit_transfer
      creditor_address = SEPA::Address.new(address(address_kind))
      build_ct(profile) { |sct| sct.add_transaction(credit_transfer_transaction(name: 'José García & Co.', creditor_address: creditor_address)) }
    else
      debtor_address = SEPA::Address.new(address(address_kind))
      build_dd(profile) { |sdd| sdd.add_transaction(direct_debit_transaction(name: 'José García & Co.', debtor_address: debtor_address)) }
    end
  end

  address_kinds = %i[structured hybrid unstructured without_town]
  accepted_addresses = lambda do |id|
    case id
    when /\Aiso\.pain\.00[18]\.00[23]/, /gbic3/, /\Aat\.\w+\.0[23]/ then %i[unstructured]
    when /\Aiso\./ then address_kinds
    when /\A(epc|cfonb|es|be|gb|sps\.sdd)\./ then %i[structured hybrid unstructured]
    when /\Aat\.\w+\.0[89]/ then %i[structured]
    else %i[structured hybrid]
    end
  end

  SEPA::ProfileRegistry.all.each do |profile|
    describe profile.id do
      accepted = accepted_addresses.call(profile.id)

      accepted.each do |kind|
        it "writes a valid file with a #{kind} address" do
          xml = message_with(profile, kind).to_xml

          expect(xml).to validate_against(profile.xsd_path)
          expect(xml).to have_xml(counterparty_name(profile), fitted_name(profile.features.charset))
        end
      end

      (address_kinds - accepted).each do |kind|
        it "rejects a file with a #{kind} address" do
          expect { message_with(profile, kind).to_xml }.to raise_error(SEPA::Error)
        end
      end

      next if profile.id.start_with?('iso.')

      it 'uses the schema of its country, or the ISO one' do
        expected = national_xsds.fetch(profile.id) { iso_xsds.fetch(profile.id.split('.')[1, 2].join('.')) }

        expect(profile.xsd_path).to eq(expected)
      end
    end
  end

  describe 'country resolution' do
    def resolved(family, country)
      versions = family == :credit_transfer ? %i[latest v03 v09 v13] : %i[latest v02 v08 v12]
      versions.map { |version| SEPA::ProfileRegistry.recommended(family: family, country: country, version: version).id[/\A\w+\.\w+\.\d+/] }
    end

    { nil => 'epc', it: 'epc', gr: 'epc', bg: 'epc', me: 'epc', nl: 'epc', rs: 'epc', je: 'epc',
      fr: 'cfonb', es: 'es', be: 'be', de: 'dk', at: 'at', ch: 'sps', gb: 'gb' }.each do |country, layer|
      it "resolves country: #{country.inspect} to the #{layer} profiles, :latest being v13 and v12" do
        expect(resolved(:credit_transfer, country)).to eq(["#{layer}.sct.13", "#{layer}.sct.03", "#{layer}.sct.09", "#{layer}.sct.13"])
        expect(resolved(:direct_debit, country)).to eq(["#{layer}.sdd.12", "#{layer}.sdd.02", "#{layer}.sdd.08", "#{layer}.sdd.12"])
      end
    end
  end
end
