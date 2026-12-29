# frozen_string_literal: true

module SEPA
  # Scheme rules an XSD cannot express. A profile calls `validate(record, profile)`
  # on each of its validators with the message, then with every transaction.
  module Rules
    class Base
      private

      def reject!(profile, message)
        raise SEPA::ValidationError, "[#{profile.id}] #{message}"
      end
    end
  end
end
