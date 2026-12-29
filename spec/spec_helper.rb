# frozen_string_literal: true

require 'simplecov'

SimpleCov.start do
  skip '/spec/'
end

require 'sepa_rator'

# Via their entry files, so the real schema-root registration path is tested.
require_relative '../sepa_rator-at/lib/sepa_rator/at'
require_relative '../sepa_rator-dk/lib/sepa_rator/dk'
require_relative '../sepa_rator-sps/lib/sepa_rator/sps'

require 'active_support/testing/time_helpers'

Dir[File.expand_path(File.join(__dir__, 'support', '**', '*.rb'))].each { |f| require f }

RSpec.configure do |config|
  config.include ActiveSupport::Testing::TimeHelpers
  config.filter_run_when_matching :focus

  config.before(:suite) do
    ActiveModel::Validations.include(SEPA::TestValidationHelpers)
  end
  config.disable_monkey_patching!

  config.order = 'random'
end
