# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Profiles::AT do
  describe 'PSA subsets' do
    psa = {
      described_class::SCT_03 => 'at/pain.001.001.03.at.004.xsd',
      described_class::SCT_09 => 'at/pain.001.001.09.at.005.xsd',
      described_class::SDD_02 => 'at/pain.008.001.02.at.004.xsd',
      described_class::SDD_08 => 'at/pain.008.001.08.at.004.xsd'
    }.freeze

    # Elements the PSA subsets reduce to a single child, kept out of the XSD
    # check: the AT XSDs allow the ISO sequence and leave the rule to prose.
    def single_child_paths = %w[//GrpHdr/InitgPty //GrpHdr/InitgPty/Id/OrgId //RmtInf //FinInstnId]

    def xml_doc(xml) = Nokogiri::XML(xml).remove_namespaces!

    def children_of(xml, xpath) = xml_doc(xml).at_xpath(xpath).element_children.map(&:name)

    def psa_address(profile)
      if profile.iso_schema.end_with?('08', '09')
        SEPA::Address.new(country_code: 'AT', street_name: 'Hauptstrasse', building_number: '1', post_code: '1010', town_name: 'Wien')
      else
        SEPA::Address.new(country_code: 'AT', address_line1: 'Hauptstrasse 1', address_line2: '1010 Wien')
      end
    end

    def psa_message(profile, account = {})
      if profile.family == :credit_transfer
        build_ct(profile, account) { |sct| sct.add_transaction(credit_transfer_transaction(creditor_address: psa_address(profile))) }
      else
        build_dd(profile, account) { |sdd| sdd.add_transaction(direct_debit_transaction(debtor_address: psa_address(profile))) }
      end
    end

    psa.each do |profile, xsd|
      context profile.id do
        it 'writes a single child wherever the subset requires it' do
          doc = xml_doc(psa_message(profile).to_xml)

          single_child_paths.each do |path|
            doc.xpath(path).each { |node| expect(node.element_children.size).to eq(1), path }
          end
        end

        it 'writes only the name in InitgPty without an explicit identifier' do
          xml = psa_message(profile).to_xml

          expect(children_of(xml, '//GrpHdr/InitgPty')).to eq(['Nm'])
          expect(xml).to validate_against(xsd)
        end

        it 'writes only the initiating party BIC in InitgPty' do
          xml = psa_message(profile, initiating_party_bic: 'RLNWATWWXXX').to_xml

          expect(children_of(xml, '//GrpHdr/InitgPty')).to eq(['Id'])
          expect(children_of(xml, '//GrpHdr/InitgPty/Id/OrgId').size).to eq(1)
          expect(xml).to validate_against(xsd)
        end

        it 'rejects contact details' do
          expect { psa_message(profile, contact_details: SEPA::ContactDetails.new(name: 'Jane Doe')).to_xml }
            .to raise_error(SEPA::SchemaValidationError, /CtctDtls/)
        end
      end
    end

    { described_class::SCT_03 => { initiating_party_identifier: 'ACME-001' },
      described_class::SCT_09 => { initiating_party_identifier: 'ACME-001' },
      described_class::SDD_08 => { initiating_party_lei: SEPA::TestData::LEI } }.each do |profile, second|
      it "rejects more than one initiating party identifier on #{profile.id}" do
        expect { psa_message(profile, initiating_party_bic: 'RLNWATWWXXX', **second).to_xml }
          .to raise_error(SEPA::ValidationError, /only one of the initiating_party/)
      end
    end

    it 'keeps the creditor identifier in CdtrSchmeId only' do
      sdd = psa_message(described_class::SDD_08)
      doc = xml_doc(sdd.to_xml)

      expect(doc.at_xpath('//GrpHdr/InitgPty//Othr')).to be_nil
      expect(doc.at_xpath('//CdtrSchmeId//Othr/Id').text).to eq(SEPA::TestData::CREDITOR_IDENTIFIER)
    end

    it 'writes the initiating party LEI alone on v08/v09' do
      xml = psa_message(described_class::SDD_08, initiating_party_lei: SEPA::TestData::LEI).to_xml

      expect(children_of(xml, '//GrpHdr/InitgPty/Id/OrgId')).to eq(['LEI'])
      expect(xml).to validate_against('at/pain.008.001.08.at.004.xsd')
    end

    [described_class::SCT_03, described_class::SCT_09].each do |profile|
      it "takes the scheme BANK in InitgPty, next to a debtor identifier, on #{profile.id}" do
        xml = psa_message(profile, initiating_party_identifier: 'ACME-001', initiating_party_scheme: 'BANK', debtor_identifier: 'ACME-002').to_xml

        expect(xml).to have_xml('//GrpHdr/InitgPty/Id/OrgId/Othr/SchmeNm/Cd', 'BANK')
        expect(xml).to have_xml('//PmtInf/Dbtr/Id/OrgId/Othr/Id', 'ACME-002')
      end
    end

    it 'writes the initiating party identifier alone for a debtor' do
      xml = psa_message(described_class::SCT_09, initiating_party_identifier: 'ACME-001').to_xml

      expect(children_of(xml, '//GrpHdr/InitgPty/Id/OrgId')).to eq(['Othr'])
      expect(xml).to validate_against('at/pain.001.001.09.at.005.xsd')
    end

    it 'rejects an agent LEI and an account address on v08/v09' do
      address = SEPA::Address.new(country_code: 'AT', street_name: 'Hauptstrasse', building_number: '1',
                                  post_code: '1010', town_name: 'Wien')
      expect { psa_message(described_class::SDD_08, agent_lei: SEPA::TestData::LEI).to_xml }
        .to raise_error(SEPA::SchemaValidationError, /LEI/)
      expect { psa_message(described_class::SDD_08, address: address).to_xml }
        .to raise_error(SEPA::SchemaValidationError, /PstlAdr/)
    end

    it 'keeps every amendment detail and both original creditor scheme children' do
      sdd = direct_debit_message(profile: described_class::SDD_08)
      sdd.add_transaction(direct_debit_transaction(
                            original_mandate_id: 'OLD-MANDATE',
                            original_creditor_account: SEPA::CreditorAccount.new(
                              name: 'Old Creditor', creditor_identifier: SEPA::TestData::CREDITOR_IDENTIFIER
                            )
                          ))
      xml = sdd.to_xml

      expect(children_of(xml, '//AmdmntInfDtls')).to eq(%w[OrgnlMndtId OrgnlCdtrSchmeId])
      expect(children_of(xml, '//OrgnlCdtrSchmeId')).to eq(%w[Nm Id])
      expect(xml).to validate_against('at/pain.008.001.08.at.004.xsd')
    end
  end

  describe 'same-day urgent transfers (SDVA)' do
    def transfer(profile, attributes = {})
      address = SEPA::Address.new(country_code: 'AT', town_name: 'Wien') unless profile == described_class::SCT_03
      build_ct(profile) do |sct|
        sct.add_transaction(credit_transfer_transaction(service_level: 'SDVA', creditor_address: address, **attributes))
      end
    end

    [described_class::SCT_03, described_class::SCT_09].each do |profile|
      it "writes SDVA on the payment block in #{profile.id}" do
        xml = transfer(profile).to_xml

        expect(xml).to validate_against(profile.xsd_path)
        expect(xml).to have_xml('//PmtInf/PmtTpInf/SvcLvl/Cd', 'SDVA')
      end

      it "refuses an instant SDVA transfer and other service levels in #{profile.id}" do
        expect { transfer(profile, local_instrument: 'INST') }.to raise_error(SEPA::ValidationError, /local_instrument "INST" is not allowed/)
        expect { transfer(profile, service_level: 'URGP') }
          .to raise_error(SEPA::ValidationError, /service_level "URGP" is not allowed, expected "SEPA" or "SDVA"/)
      end
    end

    it 'is refused in at.sct.13' do
      expect { transfer(described_class::SCT_13) }
        .to raise_error(SEPA::ValidationError, /service_level "SDVA" is not allowed, expected "SEPA"/)
    end
  end

  it 'ships the ISO organisation codes that XmlBuilder writes in Cd, all but USID' do
    codes = Nokogiri::XML(File.read('sepa_rator-at/lib/schema/at/pain.001.codelists.xsd'))
                    .xpath("//*[@name='ISO_ExternalOrganisationIdentification1Code']//*[local-name()='enumeration']/@value")

    expect(SEPA::XmlBuilder::ORGANISATION_SCHEME_CODES).to contain_exactly(*codes.map(&:value), 'USID')
  end

  describe 'ISO-based v12/v13' do
    it 'keeps name, creditor identifier and contact details in InitgPty' do
      sdd = direct_debit_message(profile: described_class::SDD_12,
                                 contact_details: SEPA::ContactDetails.new(name: 'Jane Doe'))
      sdd.add_transaction(direct_debit_transaction)
      doc = Nokogiri::XML(sdd.to_xml).remove_namespaces!

      expect(doc.at_xpath('//GrpHdr/InitgPty').element_children.map(&:name)).to eq(%w[Nm Id CtctDtls])
      expect(doc.at_xpath('//GrpHdr/InitgPty//Othr/Id').text).to eq(SEPA::TestData::CREDITOR_IDENTIFIER)
    end

    it 'accepts a BIC and an agent LEI together' do
      sct = credit_transfer_message(profile: described_class::SCT_13, agent_lei: SEPA::TestData::LEI)
      sct.add_transaction(credit_transfer_transaction(
                            creditor_address: SEPA::Address.new(country_code: 'AT', town_name: 'Wien')
                          ))

      expect(sct.to_xml).to validate_against('iso/pain.001.001.13.xsd')
    end
  end
end
