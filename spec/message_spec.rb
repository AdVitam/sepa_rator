# frozen_string_literal: true

require 'spec_helper'

class DummyTransaction < SEPA::Transaction
  clear_validators!
end

class DummyMessage < SEPA::Message
  FAMILY = :credit_transfer
  XML_MAIN_TAG = :Dummy
  self.account_class = SEPA::Account
  self.transaction_class = DummyTransaction

  private

  def transaction_group(transaction) = transaction
end

# A profile reserved for unit tests of the abstract Message base class.
DUMMY_PROFILE = SEPA::Profile.new(
  id: 'dummy.test',
  family: :credit_transfer,
  iso_schema: 'dummy',
  xsd_path: 'iso/pain.001.001.03.xsd',
  namespace: 'urn:dummy',
  features: SEPA::ProfileFeatures.default,
  validators: [].freeze,
  transaction_stages: [].freeze,
  payment_info_stages: [].freeze,
  group_header_stages: [].freeze
)

RSpec.describe SEPA::Message do
  describe :amount_total do
    subject do
      message = DummyMessage.new(profile: DUMMY_PROFILE)
      message.add_transaction amount: 1.1
      message.add_transaction amount: 2.2
      message
    end

    it 'sums up all transactions' do
      expect(subject.amount_total).to eq(3.3)
    end

    it 'sums up selected transactions' do
      expect(subject.amount_total([subject.transactions[0]])).to eq(1.1)
    end

    it 'counts a transaction added after a first read' do
      expect { subject.add_transaction(amount: 1) }.to change(subject, :amount_total).by(1).and change { subject.transactions.size }.by(1)
    end
  end

  describe 'collections' do
    subject(:message) { DummyMessage.new(profile: DUMMY_PROFILE).tap { |message| message.add_transaction(amount: 1) } }

    it 'cannot be changed without add_transaction' do
      expect { message.transactions.shift }.to raise_error(FrozenError)
      expect { message.grouped_transactions.clear }.to raise_error(FrozenError)
      expect { message.grouped_transactions.values.first << DummyTransaction.new }.to raise_error(FrozenError)
    end

    it 'follow a transaction added after a first read' do
      expect { message.add_transaction(amount: 1, currency: 'CHF') }.to change { message.grouped_transactions.size }.by(1)
    end
  end

  describe 'copy' do
    it 'is refused, for the payments not to be sent twice' do
      %i[dup clone].each { |copy| expect { DummyMessage.new(profile: DUMMY_PROFILE).public_send(copy) }.to raise_error(TypeError, "can't copy a DummyMessage") }
    end
  end

  describe 'validation' do
    subject { DummyMessage.new(profile: DUMMY_PROFILE) }

    it 'fails with invalid account' do
      expect(subject).not_to be_valid
      expect(subject.errors_on(:account).size).to eq(2)
    end

    it 'fails without transactions' do
      expect(subject).not_to be_valid
      expect(subject.errors_on(:transactions).size).to eq(1)
    end
  end

  describe :message_identification do
    subject { DummyMessage.new(profile: DUMMY_PROFILE) }

    describe 'getter' do
      it 'returns prefixed random hex string' do
        expect(subject.message_identification).to match(%r{MSG/([a-f0-9]{2}){14}})
      end
    end

    describe 'setter' do
      it 'accepts valid ID' do
        ['gid://myMoneyApp/Payment/15108', # for example, Rails Global ID could be a candidate
         Time.now.to_f.to_s].each do |valid_msgid| # or a time based string
          subject.message_identification = valid_msgid
          expect(subject.message_identification).to eq(valid_msgid)
        end
      end

      it 'denies invalid string' do
        ['my_MESSAGE_ID/123', # contains underscore
         '',                  # blank string
         'üöäß',              # non-ASCII chars
         'A|B',
         '1' * 36].each do |arg| # too long
          expect do
            subject.message_identification = arg
          end.to raise_error(ArgumentError)
        end
      end

      it 'keeps its own frozen copy' do
        value = +'ABC'
        subject.message_identification = value
        value << '_é'

        expect(subject.message_identification).to eq('ABC').and be_frozen
        expect(DummyMessage.new(profile: DUMMY_PROFILE).message_identification).to be_frozen
      end

      it 'denies argument other than String' do
        [123,
         nil,
         :foo].each do |arg|
          expect do
            subject.message_identification = arg
          end.to raise_error(ArgumentError)
        end
      end
    end
  end

  describe :batches do
    it 'never writes a double slash when the identification is cut on a slash' do
      message = DummyMessage.new(profile: DUMMY_PROFILE)
      message.message_identification = "#{'A' * 32}/BC"
      message.add_transaction amount: 1

      expect(message.batches).to eq(["#{'A' * 32}/1"])
    end
  end

  describe :creation_date_time do
    subject { DummyMessage.new(profile: DUMMY_PROFILE) }

    describe 'getter' do
      it 'returns Time.now.iso8601' do
        freeze_time do
          expect(subject.creation_date_time).to eq(Time.now.iso8601)
        end
      end
    end

    describe 'setter' do
      it 'accepts date time strings' do
        ['2017-01-05T12:28:52', '2017-01-05T12:28:52Z', '2017-01-05T12:28:52.123Z', '2017-01-05T12:28:52+01:00'].each do |valid_dt|
          subject.creation_date_time = valid_dt
          expect(subject.creation_date_time).to eq(valid_dt)
        end
      end

      it 'keeps its own frozen copy' do
        value = +'2017-01-05T12:28:52'
        subject.creation_date_time = value
        value.replace('x')

        expect(subject.creation_date_time).to eq('2017-01-05T12:28:52').and be_frozen
        expect(DummyMessage.new(profile: DUMMY_PROFILE).creation_date_time).to be_frozen
      end

      it 'accepts a Time and a DateTime' do
        [Time.utc(2017, 1, 5, 12, 28, 52), DateTime.new(2017, 1, 5, 12, 28, 52)].each do |value|
          subject.creation_date_time = value
          expect(subject.creation_date_time).to eq(value.iso8601)
        end
      end

      it 'denies invalid string' do
        ['an arbitrary string', '', '2017-01-05 12:28:52', "x\n2017-01-05T12:28:52", '2017-01-05T12:28:52 and more'].each do |arg|
          expect do
            subject.creation_date_time = arg
          end.to raise_error(ArgumentError)
        end
      end

      it 'denies any other type' do
        [123,
         Date.new(2017, 1, 5),
         nil,
         :foo].each do |arg|
          expect do
            subject.creation_date_time = arg
          end.to raise_error(ArgumentError)
        end
      end
    end
  end
end
