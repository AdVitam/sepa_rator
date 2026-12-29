# frozen_string_literal: true

module SEPA
  module Builders
    module Transaction
      class Purpose < Stage
        def call
          return unless transaction.purpose_code

          builder.Purp { builder.Cd(transaction.purpose_code) }
        end
      end
    end
  end
end
