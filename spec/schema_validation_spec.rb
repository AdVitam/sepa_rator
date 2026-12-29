# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe SEPA::SchemaValidation do
  subject(:validator) { Class.new { include SEPA::SchemaValidation }.new }

  around do |example|
    original_roots = described_class.schema_roots.dup
    example.run
  ensure
    described_class.schema_roots.replace(original_roots)
  end

  def stub_profile(xsd_path)
    instance_double(SEPA::Profile, id: 'test.profile', xsd_path: xsd_path)
  end

  describe '#validate_final_document!' do
    def error_for(element, value)
      sct = credit_transfer_message(profile: SEPA::Profiles::ISO::SCT_09)
      sct.add_transaction(credit_transfer_transaction)
      document = Nokogiri::XML(sct.to_xml)
      document.at_xpath("//xmlns:CdtTrfTxInf//xmlns:#{element}").content = value
      validator.send(:validate_final_document!, document, SEPA::Profiles::ISO::SCT_09)
    rescue SEPA::SchemaValidationError => e
      e
    end

    it 'names the element and the transaction, and redacts long values, apostrophes included' do
      ['X' * 20, "#{'X' * 25}' is #{'X' * 25}"].each do |value|
        error = error_for('IBAN', value)

        expect(error.message).to include('transaction XYZ-1234/123', "Element 'IBAN'", "The value '[REDACTED]' is not accepted")
        expect(error.message).not_to match(/X{20}|urn:iso/)
        expect(error.transaction_references).to eq(['XYZ-1234/123'])
      end
    end

    it 'names the direct debit at fault' do
      sdd = build_dd(SEPA::Profiles::ISO::SDD_02) do |message|
        message.add_transaction(direct_debit_transaction(reference: 'OTHER', requested_date: Date.current + 9))
        message.add_transaction(direct_debit_transaction(reference: 'GOOD'))
        message.add_transaction(direct_debit_transaction(reference: 'BAD', agent_lei: SEPA::TestData::LEI))
      end

      expect { sdd.to_xml }.to raise_error(SEPA::SchemaValidationError, /transaction BAD \(number 3\): /) { |error|
        expect(error.transaction_references).to eq(['BAD'])
        expect(sdd.transactions[2].reference).to eq('BAD')
      }
    end

    it 'names every transaction of the payment block at fault' do
      sct = build_ct(SEPA::Profiles::EPC::SCT_03) do |message|
        message.message_identification = 'MSG'
        message.add_transaction(credit_transfer_transaction(reference: 'GOOD'))
        %w[BAD-1 BAD-2].each { |reference| message.add_transaction(credit_transfer_transaction(reference: reference, debtor_agent_instruction: 'x')) }
      end

      expect { sct.to_xml }.to raise_error(SEPA::SchemaValidationError, %r{payment block MSG/2: .*Element 'InstrForDbtrAgt'}) { |error|
        expect(error.transaction_references).to eq(%w[BAD-1 BAD-2])
      }
    end

    it 'names no transaction for an error in the group header' do
      sct = build_ct(SEPA::Profiles::EPC::SCT_09) { |message| message.add_transaction(credit_transfer_transaction) }
      sct.initiation_source_name = 'Software'

      expect { sct.to_xml }.to raise_error(SEPA::SchemaValidationError) { |error| expect(error.transaction_references).to be_empty }
    end

    it 'reports the missing identifiers of a custom profile' do
      nameless = Class.new(SEPA::Builders::Stage) { def call = builder.PmtId }
      profile = SEPA::Profiles::EPC::SCT_09.with(id: 'test.nameless', transaction_stages: [nameless, *SEPA::Profiles::EPC::SCT_09.transaction_stages.drop(1)])
      sct = build_ct(profile) { |message| message.add_transaction(credit_transfer_transaction) }

      expect { sct.to_xml }.to raise_error(SEPA::SchemaValidationError, /Element 'PmtId': Missing child element/)
    end

    it 'redacts a long value of a built-in type, reported right after its element' do
      sct = credit_transfer_message(profile: SEPA::Profiles::ISO::SCT_09)
      sct.add_transaction(credit_transfer_transaction)
      sct.creation_date_time = '2026-13-45T99:99:99.123456789+01:00'

      expect { sct.to_xml }.to raise_error(SEPA::SchemaValidationError, /Element 'CreDtTm': '\[REDACTED\]' is not a valid value/)
    end

    it 'keeps short values' do
      expect(error_for('BICFI', 'invalid').message).to include("The value 'invalid' is not accepted")
    end
  end

  describe '.register_schema_root' do
    it 'prepends the expanded path to the schema roots' do
      Dir.mktmpdir do |dir|
        described_class.register_schema_root("#{dir}/.")

        expect(described_class.schema_roots.first).to eq(dir)
      end
    end

    it 'does not register the same root twice, even non-normalized' do
      Dir.mktmpdir do |dir|
        expect do
          described_class.register_schema_root(dir)
          described_class.register_schema_root("#{dir}/.")
        end.to change { described_class.schema_roots.size }.by(1)
      end
    end

    it 'rejects a path that is not a directory' do
      expect { described_class.register_schema_root('/nonexistent/schemas') }
        .to raise_error(ArgumentError, %r{/nonexistent/schemas is not a directory})
    end

    it 'is exposed as SEPA.register_schema_root' do
      Dir.mktmpdir do |dir|
        SEPA.register_schema_root(dir)

        expect(described_class.schema_roots).to include(dir)
      end
    end

    SEPA::SchemaValidation::SCHEMA_GEMS.each_key do |prefix|
      it "is called by the #{prefix} entry file required in spec_helper" do
        root = File.expand_path("../sepa_rator-#{prefix}/lib/schema", __dir__)

        expect(described_class.schema_roots).to include(root)
      end
    end
  end

  describe '#load_xsd' do
    it 'resolves an XSD from a registered root' do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, 'custom'))
        FileUtils.cp(
          File.join(described_class::DEFAULT_SCHEMA_ROOT, 'iso/pain.001.001.09.xsd'),
          File.join(dir, 'custom/pain.001.001.09.xsd')
        )
        described_class.register_schema_root(dir)

        xsd = validator.send(:load_xsd, stub_profile('custom/pain.001.001.09.xsd'))

        expect(xsd).to be_a(Nokogiri::XML::Schema)
      end
    end

    it 'lets a registered root shadow the default root' do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, 'iso'))
        FileUtils.cp(
          File.join(described_class::DEFAULT_SCHEMA_ROOT, 'iso/pain.001.001.09.xsd'),
          File.join(dir, 'iso/pain.001.001.09.xsd')
        )
        described_class.register_schema_root(dir)

        path = validator.send(:resolve_xsd_path, stub_profile('iso/pain.001.001.09.xsd'))

        expect(path).to eq(File.join(dir, 'iso/pain.001.001.09.xsd'))
      end
    end

    described_class::SCHEMA_GEMS.each do |prefix, gem_name|
      it "raises an actionable error naming #{gem_name} when a #{prefix}/ XSD is missing" do
        described_class.schema_roots.replace([described_class::DEFAULT_SCHEMA_ROOT])

        expect { validator.send(:load_xsd, stub_profile("#{prefix}/missing.xsd")) }
          .to raise_error(
            SEPA::Error,
            /searched roots: .*schema.*Add gem '#{gem_name}' to your Gemfile to validate profile test\.profile/
          )
      end
    end

    it 'lists the searched roots when no companion gem matches the prefix' do
      expect { validator.send(:load_xsd, stub_profile('nowhere/missing.xsd')) }
        .to raise_error(SEPA::Error, /not found \(searched roots: .*schema.*\)\.\z/)
    end
  end
end
