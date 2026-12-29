# frozen_string_literal: true

module SEPA
  class Message
    include ActiveModel::Validations
    include SchemaValidation

    # Overridden by subclasses; used to resolve profiles via country/version hints.
    FAMILY = nil
    # Root element inside <Document>. Overridden by subclasses.
    XML_MAIN_TAG = nil

    MESSAGE_ID_REGEX = %r{\A[A-Za-z0-9+?/\-:().,' ]{1,35}\z}
    DATE_TIME_REGEX = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})?\z/

    attr_reader :account, :profile, :initiation_source_name, :initiation_source_provider

    # The account stays mutable after construction.
    validate { admit_account }
    validates_presence_of :transactions
    validates_length_of :initiation_source_name, within: 1..140, allow_nil: true
    validates_length_of :initiation_source_provider, within: 1..35, allow_nil: true
    validates_presence_of :initiation_source_name, if: :initiation_source_provider
    validates_with NestedModelValidator, attributes: :account, with: Account
    validate :validate_profile_rules

    class_attribute :account_class, :transaction_class, instance_writer: false

    # @param profile [SEPA::Profile, nil] explicit profile object. Mutually
    #   exclusive with `country:` and `version:`. Power-user path.
    # @param country [Symbol, nil] country code of **the bank that will receive
    #   and process this XML file** (not the beneficiary's bank). Resolves to
    #   the country-specific profile via {ProfileRegistry.recommended}. Falls
    #   back to the generic SEPA/EPC profile when the country has no dedicated
    #   variant registered.
    # @param version [Symbol] semantic version hint (`:latest`, `:v09`, `:v13`,
    #   …). Defaults to `:latest`.
    # @param account_options [Hash] attributes for the debtor/creditor account
    #   (`:name`, `:iban`, `:bic`, …).
    # @raise [ArgumentError] if `profile:` is mixed with `country:` / `version:`
    # @raise [SEPA::UnsupportedVersionError] if the requested version is not
    #   registered for the resolved country
    def initialize(country: nil, version: :latest, profile: nil, **account_options)
      @profile = resolve_profile(country: country, version: version, profile: profile)
      @groups = {}
      @group_numbers = {}
      @account_copies = {}.compare_by_identity
      @account = account_class.new(account_options)
      admit_account
    end

    # A copy would share the payments and could send them twice.
    def initialize_copy(_original) = raise(TypeError, "can't copy a #{self.class}")

    def initiation_source_name=(value)
      @initiation_source_name = source_text(:initiation_source_name, value)
    end

    def initiation_source_provider=(value)
      @initiation_source_provider = source_text(:initiation_source_provider, value)
    end

    # Add a transaction to the message, validated against its own rules and the
    # profile's validators. The stored transaction is a frozen copy.
    #
    # @param options [Hash] transaction attributes
    # @raise [SEPA::ValidationError] if the transaction is invalid
    def add_transaction(options)
      transaction = admit(transaction_class.new(options))
      raise_errors(transaction) unless transaction.valid?

      run_validators(transaction.freeze)
      raise_errors(transaction) if transaction.errors.any?

      group = transaction_group(transaction)
      @group_numbers[group] ||= @group_numbers.size + 1
      (@groups[group] ||= []) << transaction
      @transactions = nil
    end

    # @return [Hash{Data => Array<Transaction>}] frozen; `add_transaction` is the only way in
    def grouped_transactions
      @groups.transform_values { |transactions| transactions.dup.freeze }.freeze
    end

    # @return [Array<Transaction>] frozen list of the transactions across all groups
    def transactions
      @transactions ||= @groups.values.flatten(1).freeze
    end

    # @!method valid?
    #   Checks the values and the rules of the profile. Only {#to_xml} runs the XSD.

    # Generate the SEPA XML document using the profile provided at construction.
    #
    # @return [String] UTF-8 encoded XML
    # @raise [SEPA::ValidationError] if the message or account is invalid
    # @raise [SEPA::SchemaValidationError] if the generated XML fails XSD validation
    def to_xml
      raise_errors(self) unless valid?

      doc = Nokogiri::XML::Builder.new(encoding: 'UTF-8') do |builder|
        builder.Document(xml_namespace_attributes) do
          builder.__send__(self.class::XML_MAIN_TAG) do
            run_stages(profile.group_header_stages, builder)
            run_stages(profile.payment_info_stages, builder)
          end
        end
      end

      validate_final_document!(doc.doc, profile)
      doc.to_xml
    end

    # Identifiers and addresses checked by the profile's {Rules}.
    def references
      { message_identification: message_identification, **account.references.transform_keys { |field| "account.#{field}" } }
    end

    def postal_addresses = { 'account.address' => account.address }

    # @param selected_transactions [Array<Transaction>] subset to sum (defaults to all)
    # @return [BigDecimal] total amount
    def amount_total(selected_transactions = transactions)
      selected_transactions.sum(&:amount)
    end

    def message_identification=(value)
      raise ArgumentError, 'message_identification must be a string!' unless value.is_a?(String)

      raise ArgumentError, "message_identification does not match #{MESSAGE_ID_REGEX}!" unless value.match?(MESSAGE_ID_REGEX)

      @message_identification = value.dup.freeze
    end

    def message_identification
      @message_identification ||= "MSG/#{SecureRandom.hex(14)}".freeze
    end

    # @param value [Time, DateTime, String] a String must be an ISO 8601 date and time
    def creation_date_time=(value)
      value = value.iso8601 if value.is_a?(Time) || value.is_a?(DateTime)
      raise ArgumentError, 'creation_date_time must be a Time, a DateTime or a String!' unless value.is_a?(String)
      raise ArgumentError, "creation_date_time does not match #{DATE_TIME_REGEX}!" unless value.match?(DATE_TIME_REGEX)

      @creation_date_time = value.dup.freeze
    end

    def creation_date_time
      @creation_date_time ||= Time.now.iso8601.freeze
    end

    # Find the PmtInf ID for the batch containing a transaction with the given reference.
    def batch_id(transaction_reference)
      reference = charset.identifier(transaction_reference)
      group, = @groups.find { |_group, transactions| transactions.any? { |transaction| transaction.reference == reference } }
      payment_information_identification(group) if group
    end

    def batches
      @groups.keys.map { |group| payment_information_identification(group) }
    end

    # Unique and consecutive identifier for a <PmtInf> block, derived from
    # `message_identification` + the group's position. Invoked by builder stages.
    def payment_information_identification(group)
      suffix = "/#{@group_numbers.fetch(group)}"
      "#{message_identification[0, 35 - suffix.length].sub(%r{/+\z}, '')}#{suffix}"
    end

    private

    def charset = profile.features.charset

    def source_text(attribute, value)
      Converter.refuse_opaque(attribute, value)
      charset.text(Converter.text(value))
    end

    def admit(model, ...) = model.detach_nested_models(...).apply_charset(charset)

    def admit_account = admit(account, @account_copies)

    def raise_errors(record)
      raise SEPA::ValidationError, record.errors.full_messages.join("\n")
    end

    # The rules expect well-formed values.
    def validate_profile_rules
      run_validators(self) if errors.empty?
    rescue SEPA::ValidationError => e
      errors.add(:base, e.message)
    end

    def run_validators(record)
      profile.validators.each { |validator| validator.validate(record, profile) }
    end

    # Resolves the (country, version, profile) triple to a single Profile.
    # Passing `profile:` bypasses the country/version lookup entirely; the
    # two are mutually exclusive.
    def resolve_profile(country:, version:, profile:)
      return ProfileRegistry.recommended(family: self.class::FAMILY, country: country, version: version) unless profile

      raise ArgumentError, 'pass either `profile:` or `country:`/`version:`, not both' if country || version != :latest
      raise ArgumentError, "expected SEPA::Profile, got #{profile.class}" unless profile.is_a?(Profile)
      raise ArgumentError, "profile #{profile.id} is for #{profile.family}, not #{self.class::FAMILY}" unless profile.family == self.class::FAMILY

      profile
    end

    def run_stages(stages, builder)
      ctx = Builders::Context.new(
        message: self,
        profile: profile,
        builder: builder,
        transaction: nil
      )
      stages.each { |stage| stage.call(ctx) }
    end

    def xml_namespace_attributes
      {
        xmlns: profile.namespace,
        'xmlns:xsi': 'http://www.w3.org/2001/XMLSchema-instance',
        'xsi:schemaLocation': "#{profile.namespace} #{File.basename(profile.xsd_path)}"
      }
    end
  end
end
