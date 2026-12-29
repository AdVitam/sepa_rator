# frozen_string_literal: true

module SEPA
  module Rules
    # EPC230-15: no leading, trailing or double slash. Mandate and structured
    # creditor references are out of its scope.
    class References < Base
      FORBIDDEN = %r{\A/|//|/\z}

      def validate(record, profile)
        record.references.each do |label, value|
          next unless value&.match?(FORBIDDEN)

          reject!(profile, "#{label} must not start or end with '/' nor contain '//'")
        end
      end
    end
  end
end
