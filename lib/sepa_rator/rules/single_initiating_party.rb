# frozen_string_literal: true

module SEPA
  module Rules
    # The PSA guide allows a single InitgPty identifier; its XSDs keep the ISO sequence.
    class SingleInitiatingParty < Base
      def validate(record, profile)
        return unless record.is_a?(Message)
        return if record.account.initiating_party_identifiers.size <= 1

        reject!(profile, 'only one of the initiating_party_* identifiers is allowed')
      end
    end
  end
end
