# frozen_string_literal: true

module SEPA
  module Profiles
    # ISO 20022 generic profiles. These apply the raw ISO XSDs with no
    # community-level restriction. They are the base from which EPC, CFONB,
    # DK/DFÜ, CGI-MP etc. are composed via `Profile#with`.
    module ISO
      STAGE = Builders::Transaction
      CT_STAGE = Builders::CreditTransfer::Transaction
      DD_STAGE = Builders::DirectDebit::Transaction
      private_constant :STAGE, :CT_STAGE, :DD_STAGE

      # XSD element order: PmtId → Amt → [MndtRltdInf] → [UltmtDbtr] → [CdtrAgt] →
      #   [Cdtr] → [CdtrAcct] → [UltmtCdtr] → [InstrForCdtrAgt] →
      #   [InstrForDbtrAgt] → [Purp] → [RgltryRptg] → [RmtInf]
      CREDIT_TRANSFER_STAGES = [
        STAGE::PaymentId,
        CT_STAGE::Amount,
        CT_STAGE::CreditTransferMandate,
        STAGE::UltimateDebtor,
        CT_STAGE::CreditorAgent,
        CT_STAGE::Creditor,
        CT_STAGE::CreditorAccount,
        STAGE::UltimateCreditor,
        CT_STAGE::InstructionsForCreditorAgent,
        CT_STAGE::TxnInstructionForDebtorAgent,
        STAGE::Purpose,
        CT_STAGE::RegulatoryReporting,
        STAGE::RemittanceInformation
      ].freeze

      # XSD element order: PmtId → InstdAmt → DrctDbtTx → [UltmtCdtr] → DbtrAgt →
      #   Dbtr → DbtrAcct → [UltmtDbtr] → [Purp] → [RmtInf]
      DIRECT_DEBIT_STAGES = [
        STAGE::PaymentId,
        DD_STAGE::Amount,
        DD_STAGE::DirectDebitInfo,
        STAGE::UltimateCreditor,
        DD_STAGE::DebtorAgent,
        DD_STAGE::Debtor,
        DD_STAGE::DebtorAccount,
        STAGE::UltimateDebtor,
        STAGE::Purpose,
        STAGE::RemittanceInformation
      ].freeze

      GROUP_HEADER_STAGES = [Builders::GroupHeader].freeze
      CREDIT_TRANSFER_PAYMENT_INFO_STAGES = [Builders::CreditTransfer::PaymentInformation].freeze
      DIRECT_DEBIT_PAYMENT_INFO_STAGES = [Builders::DirectDebit::PaymentInformation].freeze

      # ─── Credit Transfer (pain.001) ──────────────────────────────────────

      SCT_03 = ProfileRegistry.register(
        Profile.new(
          id: 'iso.pain.001.001.03',
          family: :credit_transfer,
          iso_schema: 'pain.001.001.03',
          xsd_path: 'iso/pain.001.001.03.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.03',
          features: ProfileFeatures.default.with(
            bic_tag: :BIC,
            wrap_date: false,
            org_bic_tag: :BICOrBEI,
            instr_for_dbtr_agt_format: :text,
            regulatory_reporting_version: :v3
          ),
          validators: [].freeze,
          transaction_stages: CREDIT_TRANSFER_STAGES,
          payment_info_stages: CREDIT_TRANSFER_PAYMENT_INFO_STAGES,
          group_header_stages: GROUP_HEADER_STAGES
        )
      )

      SCT_09 = ProfileRegistry.register(
        SCT_03.with(
          id: 'iso.pain.001.001.09',
          iso_schema: 'pain.001.001.09',
          xsd_path: 'iso/pain.001.001.09.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.09',
          features: { bic_tag: :BICFI, wrap_date: true, org_bic_tag: :AnyBIC }
        )
      )

      SCT_13 = ProfileRegistry.register(
        SCT_09.with(
          id: 'iso.pain.001.001.13',
          iso_schema: 'pain.001.001.13',
          xsd_path: 'iso/pain.001.001.13.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.13',
          features: {
            instr_for_dbtr_agt_format: :structured,
            regulatory_reporting_version: :v10
          }
        )
      )

      # EPC AOS subsets (SEPA only); pain.001.002.03 requires BICs.
      SCT_EPC_002_03 = ProfileRegistry.register(
        SCT_03.with(
          id: 'iso.pain.001.002.03',
          iso_schema: 'pain.001.002.03',
          xsd_path: 'iso/pain.001.002.03.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.001.002.03',
          features: { charset: Charset::EPC },
          validators: Rules::SEPA_TRANSFER
        )
      )

      SCT_EPC_003_03 = ProfileRegistry.register(
        SCT_EPC_002_03.with(
          id: 'iso.pain.001.003.03',
          iso_schema: 'pain.001.003.03',
          xsd_path: 'iso/pain.001.003.03.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.001.003.03'
        )
      )

      # ─── Direct Debit (pain.008) ─────────────────────────────────────────

      SDD_02 = ProfileRegistry.register(
        Profile.new(
          id: 'iso.pain.008.001.02',
          family: :direct_debit,
          iso_schema: 'pain.008.001.02',
          xsd_path: 'iso/pain.008.001.02.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.008.001.02',
          features: ProfileFeatures.default.with(
            bic_tag: :BIC,
            wrap_date: false,
            org_bic_tag: :BICOrBEI
          ),
          validators: [].freeze,
          transaction_stages: DIRECT_DEBIT_STAGES,
          payment_info_stages: DIRECT_DEBIT_PAYMENT_INFO_STAGES,
          group_header_stages: GROUP_HEADER_STAGES
        )
      )

      SDD_08 = ProfileRegistry.register(
        SDD_02.with(
          id: 'iso.pain.008.001.08',
          iso_schema: 'pain.008.001.08',
          xsd_path: 'iso/pain.008.001.08.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.008.001.08',
          features: { bic_tag: :BICFI, org_bic_tag: :AnyBIC }
        )
      )

      SDD_12 = ProfileRegistry.register(
        SDD_08.with(
          id: 'iso.pain.008.001.12',
          iso_schema: 'pain.008.001.12',
          xsd_path: 'iso/pain.008.001.12.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.008.001.12'
        )
      )

      # EPC AOS subsets; pain.008.002.02 requires BICs.
      SDD_EPC_002_02 = ProfileRegistry.register(
        SDD_02.with(
          id: 'iso.pain.008.002.02',
          iso_schema: 'pain.008.002.02',
          xsd_path: 'iso/pain.008.002.02.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.008.002.02',
          features: { charset: Charset::EPC, smnda_in_debtor_agent: true },
          validators: Rules::SEPA_COLLECTION
        )
      )

      SDD_EPC_003_02 = ProfileRegistry.register(
        SDD_EPC_002_02.with(
          id: 'iso.pain.008.003.02',
          iso_schema: 'pain.008.003.02',
          xsd_path: 'iso/pain.008.003.02.xsd',
          namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.008.003.02'
        )
      )
    end
  end
end
