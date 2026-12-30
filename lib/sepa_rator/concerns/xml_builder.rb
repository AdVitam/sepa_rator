# frozen_string_literal: true

module SEPA
  # Stateless XML fragments shared by several builder stages.
  module XmlBuilder
    module_function

    # Element order follows PostalAddress27 XSD sequence (the superset).
    # Fields absent in older schemas are rejected by XSD validation.
    POSTAL_ADDRESS_FIELDS = [
      %i[CareOf care_of],
      %i[Dept department],
      %i[SubDept sub_department],
      %i[StrtNm street_name],
      %i[BldgNb building_number],
      %i[BldgNm building_name],
      %i[Flr floor],
      %i[UnitNb unit_number],
      %i[PstBx post_box],
      %i[Room room],
      %i[PstCd post_code],
      %i[TwnNm town_name],
      %i[TwnLctnNm town_location_name],
      %i[DstrctNm district_name],
      %i[CtrySubDvsn country_sub_division],
      %i[Ctry country_code],
      %i[AdrLine address_line1],
      %i[AdrLine address_line2]
    ].freeze

    # Element order follows Contact13 XSD sequence (the superset).
    # Othr (OtherContact1) and PrefrdMtd are handled separately.
    CONTACT_DETAILS_FIELDS = [
      %i[NmPrfx name_prefix],
      %i[Nm name],
      %i[PhneNb phone_number],
      %i[MobNb mobile_number],
      %i[FaxNb fax_number],
      %i[URLAdr url_address],
      %i[EmailAdr email_address],
      %i[EmailPurp email_purpose],
      %i[JobTitl job_title],
      %i[Rspnsblty responsibility],
      %i[Dept department]
    ].freeze

    # `ExternalOrganisationIdentification1Code`; any other scheme is proprietary.
    ORGANISATION_SCHEME_CODES = %w[BANK BDID BOID CBID CHID CINC COID CUST DUNS EMPL GS1G SREN SRET TXID USID].freeze

    def build_postal_address(builder, address)
      return unless address

      builder.PstlAdr do
        POSTAL_ADDRESS_FIELDS.each do |xml_tag, attr|
          value = address.public_send(attr)
          builder.__send__(xml_tag, value) if value
        end
      end
    end

    def build_party(builder, tag, name, address, contact_details)
      builder.__send__(tag) do
        builder.Nm(name)
        build_postal_address(builder, address)
        yield if block_given?
        build_contact_details(builder, contact_details)
      end
    end

    # EPC: a required bank without BIC is `NOTPROVIDED`, even next to its LEI.
    def build_financial_institution(builder, profile, customer, clearing_id: nil, required: true)
      builder.FinInstnId do
        builder.__send__(profile.features.bic_tag, customer.bic) if customer.bic
        build_clearing_member(builder, clearing_id, profile.features.clearing_system) if clearing_id
        builder.LEI(customer.agent_lei) if customer.agent_lei
        builder.Othr { builder.Id('NOTPROVIDED') } if required && !customer.bic && !clearing_id
      end
    end

    def build_clearing_member(builder, clearing_id, clearing_system)
      builder.ClrSysMmbId do
        builder.ClrSysId { builder.Cd(clearing_system) } if clearing_system
        builder.MmbId(clearing_id)
      end
    end

    def build_organisation_id(builder, profile, identifier, scheme: nil, sender: nil)
      bic = sender&.initiating_party_bic
      lei = sender&.initiating_party_lei
      return unless identifier || bic || lei

      builder.Id do
        builder.OrgId do
          builder.__send__(profile.features.org_bic_tag, bic) if bic
          builder.LEI(lei) if lei
          build_other_identification(builder, identifier, scheme) if identifier
        end
      end
    end

    def build_other_identification(builder, identifier, scheme)
      builder.Othr do
        builder.Id(identifier)
        builder.SchmeNm { build_code_or_proprietary(builder, scheme, ORGANISATION_SCHEME_CODES) } if scheme
      end
    end

    def build_code_or_proprietary(builder, value, codes)
      codes.include?(value) ? builder.Cd(value) : builder.Prtry(value)
    end

    def build_creditor_identifier(builder, creditor_identifier)
      builder.Id do
        builder.PrvtId do
          builder.Othr do
            builder.Id(creditor_identifier)
            builder.SchmeNm { builder.Prtry('SEPA') }
          end
        end
      end
    end

    def build_contact_details(builder, contact_details)
      return unless contact_details

      builder.CtctDtls do
        CONTACT_DETAILS_FIELDS.each do |xml_tag, attr|
          value = contact_details.public_send(attr)
          builder.__send__(xml_tag, value) if value
        end
        contact_details.other_contacts&.each do |contact|
          builder.Othr do
            builder.ChanlTp(contact[:channel_type])
            builder.Id(contact[:id]) if contact[:id]
          end
        end
        builder.PrefrdMtd(contact_details.preferred_method) if contact_details.preferred_method
      end
    end

    def build_iban_account(builder, tag, iban)
      builder.__send__(tag) do
        builder.Id do
          builder.IBAN(iban)
        end
      end
    end

    # Exact decimal notation, at least 2 decimals: excess digits are left for the XSD to reject.
    def format_amount(value)
      units, decimals = BigDecimal(value.to_s).to_s('F').split('.')
      "#{units}.#{decimals.ljust(2, '0')}"
    end
  end
end
