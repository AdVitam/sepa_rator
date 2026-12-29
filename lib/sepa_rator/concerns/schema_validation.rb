# frozen_string_literal: true

module SEPA
  module SchemaValidation
    DEFAULT_SCHEMA_ROOT = File.expand_path('../../schema', __dir__).freeze
    # So missing-schema errors can name the companion gem to install.
    SCHEMA_GEMS = { 'at' => 'sepa_rator-at', 'dk' => 'sepa_rator-dk', 'sps' => 'sepa_rator-sps' }.freeze
    # Keyed by resolved absolute path so a late-registered root takes
    # effect immediately.
    SCHEMA_CACHE = {} # rubocop:disable Style/MutableConstant -- intentional cache
    SCHEMA_CACHE_MUTEX = Mutex.new
    TRANSACTION = "local-name()='CdtTrfTxInf' or local-name()='DrctDbtTxInf'"
    private_constant :TRANSACTION

    class << self
      def schema_roots
        @schema_roots ||= [DEFAULT_SCHEMA_ROOT]
      end

      def register_schema_root(path)
        expanded = File.expand_path(path)
        raise ArgumentError, "register_schema_root: #{expanded} is not a directory" unless File.directory?(expanded)

        schema_roots.unshift(expanded) unless schema_roots.include?(expanded)
      end
    end

    private

    def validate_final_document!(document, profile)
      xsd = load_xsd(profile)

      validation_errors = xsd.validate(document)
      return if validation_errors.empty?

      located = validation_errors.map { |error| [faulty_element(document, error), sanitize_schema_error(error.message)] }
      numbers = document.xpath("//*[#{TRANSACTION}]").each.with_index(1).to_h
      details = located.map { |element, message| [element_label(element, numbers), message].compact.join(': ') }
      raise SEPA::SchemaValidationError.new(
        "Incompatible with profile #{profile.id}: #{details.join(', ')}",
        validation_errors.map(&:message),
        transaction_references: located.filter_map(&:first).uniq.flat_map { |element| element.css('PmtId > EndToEndId').map(&:text) }.uniq
      )
    end

    # The transaction, else the payment block. Error paths are positional: `/*/*/*[2]/*[149]/…`.
    def faulty_element(document, error)
      node = error.path && document.at_xpath(error.path)
      node&.at_xpath("ancestor-or-self::*[#{TRANSACTION} or local-name()='PmtInf'][1]")
    end

    def element_label(element, numbers)
      return unless element
      return "payment block #{element.at_css('PmtInfId')&.text}" if element.name == 'PmtInf'

      "transaction #{element.at_css('PmtId > EndToEndId')&.text} (number #{numbers[element]})"
    end

    # Values can carry personal data (IBAN, names); element names cannot, and
    # dropping their namespace keeps them under the redaction threshold.
    # `.*` is greedy because the value itself can hold an apostrophe.
    def sanitize_schema_error(message)
      message.gsub(/\{http[^}]*\}|\{urn[^}]*\}/, '')
             .sub(/(The value |Element '[^']*': )'(.*)'(?= (?:has|is) )/m) { "#{::Regexp.last_match(1)}'#{redact(::Regexp.last_match(2))}'" }
    end

    def redact(value) = value.length < 20 ? value : '[REDACTED]'

    def load_xsd(profile)
      path = resolve_xsd_path(profile)
      cached = SCHEMA_CACHE[path]
      return cached if cached

      SCHEMA_CACHE_MUTEX.synchronize do
        SCHEMA_CACHE[path] ||= read_xsd(path)
      end
    end

    def resolve_xsd_path(profile)
      SchemaValidation.schema_roots
                      .map { |root| File.join(root, profile.xsd_path) }
                      .find { |candidate| File.file?(candidate) } ||
        raise_missing_schema!(profile)
    end

    def read_xsd(path)
      # File.open (not File.read) so Nokogiri can resolve xs:include/xs:redefine
      # relative to the XSD file's directory (needed for AT/PSA schemas).
      File.open(path) { |f| Nokogiri::XML::Schema(f) }
    end

    def raise_missing_schema!(profile)
      gem_name = SCHEMA_GEMS[profile.xsd_path.split('/').first]
      hint = gem_name ? " Add gem '#{gem_name}' to your Gemfile to validate profile #{profile.id}." : ''
      raise SEPA::Error,
            "[#{profile.id}] XSD file #{profile.xsd_path} not found " \
            "(searched roots: #{SchemaValidation.schema_roots.join(', ')}).#{hint}"
    end
  end
end
