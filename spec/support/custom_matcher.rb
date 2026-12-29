# frozen_string_literal: true

require 'rspec/expectations'
require 'nokogiri'

RSpec::Matchers.define :validate_against do |xsd|
  match do |actual|
    relative = xsd.include?('/') ? xsd : "iso/#{xsd}"
    path = SEPA::SchemaValidation.schema_roots
                                 .map { |root| File.join(root, relative) }
                                 .find { |candidate| File.file?(candidate) }
    raise "XSD #{relative} not found in #{SEPA::SchemaValidation.schema_roots.inspect}" unless path

    @schema = File.open(path) { |f| Nokogiri::XML::Schema(f) }
    @doc = Nokogiri::XML(actual)

    expect(@schema).to be_valid(@doc)
  end

  failure_message do |_actual|
    @schema.validate(@doc).join("\n")
  end
end

RSpec::Matchers.define :have_xml do |xpath, text|
  match do |actual|
    doc = Nokogiri::XML(actual)
    doc.remove_namespaces! # so we can use shorter xpath's without any namespace

    nodes = doc.xpath(xpath)
    expect(nodes).not_to be_empty
    if text
      nodes.each do |node|
        if text.is_a?(Regexp)
          expect(node.content).to match(text)
        else
          expect(node.content).to eq(text)
        end
      end
    end
    true
  end
end

RSpec::Matchers.define :accept do |*values, options|
  errors = lambda do |model, attribute, value|
    model.new(attribute => value).errors_on(attribute)
  end
  cases = Array(options[:for]).product(values)

  match { |model| cases.all? { |attribute, value| errors.call(model, attribute, value).empty? } }
  match_when_negated { |model| cases.all? { |attribute, value| errors.call(model, attribute, value).any? } }

  failure_message do |model|
    cases.filter_map do |attribute, value|
      messages = errors.call(model, attribute, value)
      "#{attribute} #{value.inspect} #{messages.join(', ')}" if messages.any?
    end.join("\n")
  end

  failure_message_when_negated do |model|
    accepted = cases.select { |attribute, value| errors.call(model, attribute, value).empty? }
    "expected errors for #{accepted.map { |attribute, value| "#{attribute} #{value.inspect}" }.join(', ')}"
  end
end
