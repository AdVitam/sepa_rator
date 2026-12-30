# frozen_string_literal: true

module SEPA
  module Rules
    # The DK and AEB guides ask for instant and ordinary transfers in separate files.
    class SeparateInstant < Base
      def validate(record, profile)
        return unless record.is_a?(Message)
        return if record.transactions.map { |transaction| transaction.local_instrument == 'INST' }.uniq.size <= 1

        reject!(profile, 'instant and ordinary transfers must not be mixed in one message')
      end
    end
  end
end
