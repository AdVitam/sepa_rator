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

    it 'turns blank values into nil' do
      %i[label ref country amount day entries].product([nil, '', " \n\t"]).each do |attribute, blank|
        instance = model.new
        instance.public_send(:"#{attribute}=", blank)

        expect(instance.public_send(attribute)).to be_nil
      end
    end

    it 'lists the attributes the character set applies to, inherited ones included' do
      child = Class.new(model) { convert :note, to: :text }

      expect(child.charset_attributes).to eq(label: :text, ref: :identifier, entries: :nested, note: :text)
      expect(model.charset_attributes).not_to include(:note)
    end

    it 'raises for an unknown converter' do
      expect { Class.new { extend SEPA::Converter }.convert(:x, to: :unknown) }
        .to raise_error(ArgumentError, /does not exist/)
    end
  end

  describe 'blank values in the models' do
    let(:objects_and_booleans) do
      %i[address contact_details creditor_address creditor_contact_details debtor_address debtor_contact_details
         creditor_account original_creditor_account batch_booking same_mandate_new_debtor_agent]
    end

    [SEPA::DebtorAccount, SEPA::CreditorAccount, SEPA::Address, SEPA::ContactDetails,
     SEPA::CreditTransferTransaction, SEPA::DirectDebitTransaction].each do |model|
      it "are nil in every #{model.name} field" do
        writers = model.public_instance_methods.grep(/\A[a-z_]+\d?=\z/)
        fields = writers.map { |name| name.to_s.delete_suffix('=').to_sym }.select { |name| model.method_defined?(name) } - objects_and_booleans
        expect(fields).not_to be_empty

        fields.product(['', '   ']).each do |field, blank|
          instance = model.new
          instance.public_send(:"#{field}=", blank)

          expect([field, instance.public_send(field)]).to eq([field, field == :reference ? 'NOTPROVIDED' : nil])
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

    it 'does not convert zero value' do
      expect(described_class.decimal(0)).to be_nil
    end

    it 'does not convert negative value' do
      expect(described_class.decimal(-3)).to be_nil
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

    it 'converts the values, symbolizes the keys and drops the blank entries' do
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
