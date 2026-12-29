# frozen_string_literal: true

module SEPA
  module Builders
    # One `PmtInf` per group. Subclasses define `PAYMENT_METHOD`, `TRANSACTION_TAG`
    # and `build_group`, which writes everything between the control sum and the transactions.
    class PaymentInformation < Stage
      def call
        message.grouped_transactions.each do |group, transactions|
          builder.PmtInf do
            build_header(group, transactions)
            build_group(group)
            transactions.each { |transaction| build_transaction(transaction, group) }
          end
        end
      end

      private

      def build_header(group, transactions)
        builder.PmtInfId(message.payment_information_identification(group))
        builder.PmtMtd(self.class::PAYMENT_METHOD)
        builder.BtchBookg(group.batch_booking)
        builder.NbOfTxs(transactions.length)
        builder.CtrlSum(XmlBuilder.format_amount(message.amount_total(transactions)))
      end

      def build_transaction(transaction, group)
        transaction_context = context.with(transaction: transaction, group: group)
        builder.__send__(self.class::TRANSACTION_TAG) do
          profile.transaction_stages.each { |stage| stage.call(transaction_context) }
        end
      end
    end
  end
end
