# frozen_string_literal: true

module SEPA
  DirectDebitGroup = Data.define(
    :requested_date,
    :currency,
    :local_instrument,
    :sequence_type,
    :batch_booking,
    :account,
    :instruction_priority,
    :charge_bearer
  )

  class DirectDebit < Message
    FAMILY = :direct_debit
    XML_MAIN_TAG = :CstmrDrctDbtInitn

    self.account_class = CreditorAccount
    self.transaction_class = DirectDebitTransaction

    validate do |record|
      errors.add(:base, 'CORE, COR1 AND B2B must not be mixed in one message!') if record.transactions.map(&:local_instrument).uniq.size > 1
    end

    validate :validate_account_is_written

    private

    # The name, IBAN, BIC and creditor identifier identify the account; the rest is content.
    def validate_account_is_written
      fields = %i[address agent_lei clearing_id]
      fields << :contact_details if profile.features.exclusive_initiating_party
      fields.select! { |field| account.public_send(field) }
      return if fields.empty? || transactions.empty?

      accounts = @groups.keys.map(&:account).uniq
      fields.each do |field|
        next if accounts.any? { |written| comparable(written.public_send(field)) == comparable(account.public_send(field)) }

        errors.add(:base, "account.#{field} would be lost: every transaction has its own creditor_account")
      end
    end

    def comparable(value) = value.respond_to?(:signature) ? value.signature : value

    def transaction_group(transaction)
      DirectDebitGroup.new(
        requested_date: transaction.requested_date,
        currency: transaction.currency,
        local_instrument: transaction.local_instrument,
        sequence_type: transaction.sequence_type,
        batch_booking: transaction.batch_booking,
        account: batch_account(transaction.creditor_account),
        instruction_priority: transaction.instruction_priority,
        charge_bearer: transaction.charge_bearer || 'SLEV'
      )
    end

    # Groups compare accounts by identity: equal creditor accounts must resolve to one object.
    def batch_account(creditor_account)
      return account unless creditor_account

      (@batch_accounts ||= {})[creditor_account.signature] ||= creditor_account
    end
  end
end
