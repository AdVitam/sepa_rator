# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Converter do
  describe '.convert' do
    let(:model) do
      Class.new do
        extend SEPA::Converter

        convert :label, to: :text
        convert :ref, to: :identifier
        convert :country, to: :code
        convert :email, to: :verbatim
        convert :amount, to: :decimal
        convert :day, to: :date
        convert :entries, to: :nested
      end
    end

    it 'only sanitizes text, identifier and code setters' do
      instance = model.new
      instance.label = "José &\nCo\x00"
      instance.ref = "Réf_é\n1"
      instance.country = "fr\t"

      expect(instance.label).to eq('José & Co')
      expect(instance.ref).to eq('Réf_é 1')
      expect(instance.country).to eq('fr')
    end

    it 'replaces the invalid bytes of a text the character set leaves alone' do
      expect(model.new.tap { |instance| instance.email = "andr\xE9@example.com" }.email).to eq('andr.@example.com')
    end

    it 'turns a blank text into nil, and keeps a blank code, identifier or date' do
      expected = { label: nil, email: nil, amount: nil, entries: nil, ref: '', country: '', day: '' }

      expected.keys.product(['', " \n\t"]).each do |attribute, blank|
        instance = model.new
        instance.public_send(:"#{attribute}=", blank)
        expect([attribute, instance.public_send(attribute)]).to eq([attribute, expected[attribute]])

        instance.public_send(:"#{attribute}=", nil)
        expect(instance.public_send(attribute)).to be_nil
      end
    end

    it 'never rewrites a code: refused by the validation, except for the spaces around it' do
      ["MND\n001", "MND\x001", "MND\x7F1", "MND\xE9", "MND\xE9".b, "MND\uFFFD"].each do |value|
        expect(model.new.tap { |instance| instance.country = value }.country).to eq(''), value.inspect
      end
      [" MND-1\n", 'MND-1'.b, 'MND-1'.encode('UTF-16LE')].each do |value|
        expect(model.new.tap { |instance| instance.country = value }.country).to eq('MND-1'), value.inspect
      end
    end

    it 'refuses a boolean, a collection or an object without a text of its own' do
      values = [true, false, %w[a b], { a: 1 }, Set['a'], 1..3, Struct.new(:a).new(1), Object.new, Data.define(:a).new(a: 1)]
      %i[label ref country email amount day].product(values).each do |attribute, value|
        expect { model.new.public_send(:"#{attribute}=", value) }
          .to raise_error(SEPA::ValidationError, "#{attribute} must be a text, a number or a date, got #{value.class}")
      end
    end

    it 'refuses an object that stands for a hash, such as the parameters of a Rails controller' do
      parameters = Class.new do
        def to_h = { a: 1 }
        def to_s = to_h.to_s
      end

      expect { model.new.label = parameters.new }.to raise_error(SEPA::ValidationError, /label must be a text, a number or a date/)
    end

    it 'converts any other value to its text' do
      [:a, 12, Date.new(2026, 1, 2)].each do |value|
        expect(model.new.tap { |instance| instance.label = value }.label).to eq(value.to_s)
      end
    end

    it 'writes a BigDecimal in plain digits' do
      expect(model.new.tap { |instance| instance.ref = BigDecimal('98765432101') }.ref).to eq('98765432101.0')
    end

    it 'freezes the texts, for a change to the string of the caller not to reach the file' do
      instance = model.new
      %i[label ref country email].each do |attribute|
        instance.public_send(:"#{attribute}=", +'a@b.fr')
        expect(instance.public_send(attribute)).to be_frozen, attribute.to_s
      end
    end

    it 'lists the kind of each attribute, inherited ones included' do
      child = Class.new(model) { convert :note, to: :text }

      expect(child.converted_attributes).to eq(label: :text, ref: :identifier, country: :code, email: :verbatim, amount: :decimal, day: :date, entries: :nested, note: :text)
      expect(model.converted_attributes).not_to include(:note)
    end

    it 'raises for an unknown converter' do
      expect { Class.new { extend SEPA::Converter }.convert(:x, to: :unknown) }
        .to raise_error(ArgumentError, /does not exist/)
    end

    it 'raises for an unknown option' do
      expect { Class.new { extend SEPA::Converter }.convert(:x, to: :text, max: 35) }.to raise_error(ArgumentError, /max/)
    end
  end

  describe 'blank values in the models' do
    let(:objects_and_booleans) do
      %i[address contact_details creditor_address creditor_contact_details debtor_address debtor_contact_details
         creditor_account original_creditor_account batch_booking same_mandate_new_debtor_agent]
    end
    let(:left_to_the_schema) { %i[name_prefix preferred_method] }

    {
      SEPA::DebtorAccount => %i[name],
      SEPA::CreditorAccount => %i[name],
      SEPA::Address => SEPA::Address::FIELDS - %i[country_code],
      SEPA::ContactDetails => %i[name phone_number mobile_number fax_number email_address email_purpose url_address job_title
                                 responsibility department other_contacts],
      SEPA::CreditTransferTransaction => %i[name amount remittance_information structured_remittance_issuer ultimate_debtor_name ultimate_creditor_name
                                            additional_remittance_information debtor_agent_instruction instruction_for_debtor_agent
                                            instructions_for_creditor_agent regulatory_reportings],
      SEPA::DirectDebitTransaction => %i[name amount remittance_information structured_remittance_issuer ultimate_debtor_name ultimate_creditor_name
                                         additional_remittance_information]
    }.each do |model, texts|
      it "count as nil in the texts of #{model.name}, and are refused in any other field" do
        writers = model.public_instance_methods.grep(/\A[a-z_]+\d?=\z/)
        fields = writers.map { |name| name.to_s.delete_suffix('=').to_sym }.select { |name| model.method_defined?(name) } - objects_and_booleans
        expect(fields).not_to be_empty

        fields.product(['', '   ']).each do |field, blank|
          instance = model.new
          instance.public_send(:"#{field}=", blank)

          expect([field, instance.public_send(field).nil?]).to eq([field, texts.include?(field)])
          expect([field, instance.errors_on(field)]).not_to eq([field, []]) unless [*texts, *left_to_the_schema].include?(field)
        end
      end
    end
  end

  describe '.decimal' do
    it 'converts Integer to BigDecimal' do
      expect(described_class.decimal(42)).to eq(BigDecimal('42.00'))
    end

    it 'converts Float to BigDecimal' do
      expect(described_class.decimal(42.12)).to eq(BigDecimal('42.12'))
    end

    it 'rounds' do
      expect(described_class.decimal(1.345)).to eq(BigDecimal('1.35'))
    end

    it 'does not convert invalid value' do
      expect(described_class.decimal('xyz')).to be_nil
      expect(described_class.decimal('NaN')).to be_nil
      expect(described_class.decimal('Infinity')).to be_nil
    end
  end

  describe '.date' do
    let(:date) { Date.new(2025, 1, 5) }

    it 'converts dates, times and ISO strings to a plain Date' do
      [date, Time.new(2025, 1, 5, 23, 59), DateTime.new(2025, 1, 5, 12), Time.utc(2025, 1, 5).in_time_zone('Asia/Tokyo'),
       '2025-01-05', " 2025-01-05\n"].each do |value|
        expect(described_class.date(value)).to eq(date).and be_instance_of(Date)
      end
    end

    it 'leaves anything else for the validation to report' do
      ['2025-01-05xx', '20250105', '2025-1-5', '25-01-05', '12025-01-05', '2025-01-05T10:00:00Z', '2025-02-30', '05/01/2025', 20_250_105, :today].each do |value|
        expect(described_class.date(value)).to eq(value)
      end
    end
  end

  describe '.nested' do
    let(:reporting) do
      { 'indicator' => 'CRED ', authority: { name: '', country: nil },
        details: [{}, { date: '2025-01-05', amount: { value: 1.5, currency: 'EUR' }, information: ['', +"Line\n1", 2] }] }
    end

    it 'converts the values, symbolizes the keys and drops the empty entries' do
      expect(described_class.nested([reporting, {}])).to eq(
        [{ indicator: 'CRED',
           details: [{ date: Date.new(2025, 1, 5), amount: { value: 1.5, currency: 'EUR' }, information: ['Line 1', '2'] }] }]
      )
    end

    it 'returns a deeply frozen copy and leaves the caller value untouched' do
      snapshot = Marshal.load(Marshal.dump(reporting))
      copy = described_class.nested([reporting])

      expect(reporting).to eq(snapshot)
      expect([reporting, reporting[:details], reporting[:details].last[:information][1]]).to all(satisfy { |value| !value.frozen? })
      expect(copy).to be_frozen
      expect(copy.dig(0, :details, 0, :information)).to be_frozen.and all(be_frozen)
    end
  end
end
