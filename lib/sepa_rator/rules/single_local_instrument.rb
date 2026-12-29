# frozen_string_literal: true

module SEPA
  module Rules
    # The DK guide forbids mixing instant and ordinary transfers: each has its own EBICS order type.
    class SingleLocalInstrument < Base
      def validate(record, profile)
        return unless record.is_a?(Message)
        return if record.transactions.map(&:local_instrument).uniq.size <= 1

        reject!(profile, 'instant and ordinary transfers must not be mixed in one message')
      end
    end
  end
end
