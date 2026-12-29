# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Profile do
  # Fake stages must respond to .call to satisfy the profile's
  # registration-time shape check.
  def self.fake_stage(name)
    Class.new do
      define_singleton_method(:call) { |_ctx| nil }
      define_singleton_method(:inspect) { "FakeStage(#{name})" }
    end
  end
  let(:stage_a) { self.class.fake_stage(:a) }
  let(:stage_b) { self.class.fake_stage(:b) }
  let(:stage_c) { self.class.fake_stage(:c) }
  let(:validator_a) { SEPA::Rules::References.new }
  let(:validator_b) { SEPA::Rules::PostalAddress.new(unstructured: true) }

  let(:base) do
    described_class.new(
      id: 'iso.pain.001.001.09',
      family: :credit_transfer,
      iso_schema: 'pain.001.001.09',
      xsd_path: 'iso/pain.001.001.09.xsd',
      namespace: 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.09',
      features: SEPA::ProfileFeatures.default,
      validators: [validator_a].freeze,
      transaction_stages: [stage_a, stage_b].freeze,
      payment_info_stages: [].freeze,
      group_header_stages: [].freeze
    )
  end

  describe '#with' do
    it 'returns a new profile, leaving the original untouched' do
      derived = base.with(id: 'epc.sct.09')
      expect(derived.id).to eq 'epc.sct.09'
      expect(base.id).to eq 'iso.pain.001.001.09'
      expect(derived).not_to equal(base)
    end

    it 'merges features field-by-field via ProfileFeatures#with' do
      derived = base.with(features: { regulatory_reporting_version: :v10 })
      expect(derived.features.regulatory_reporting_version).to eq :v10
      expect(derived.features.bic_tag).to eq base.features.bic_tag
    end

    it 'replaces list fields and keeps them frozen' do
      derived = base.with(validators: [validator_b], transaction_stages: [stage_c])
      expect(derived.validators).to eq([validator_b]).and be_frozen
      expect(derived.transaction_stages).to eq([stage_c]).and be_frozen
      expect(base.validators).to eq [validator_a]
    end

    it 'rejects an unknown feature' do
      expect { base.with(features: { bic_tga: :BIC }) }.to raise_error(ArgumentError, /bic_tga/)
    end

    it 'overrides scalar fields outright' do
      derived = base.with(xsd_path: 'dk/pain.001.001.09_AXZ_GBIC5.xsd', namespace: 'dk://foo')
      expect(derived.xsd_path).to eq 'dk/pain.001.001.09_AXZ_GBIC5.xsd'
      expect(derived.namespace).to eq 'dk://foo'
    end
  end

  describe '.new validation' do
    it 'rejects an invalid family symbol' do
      expect do
        described_class.new(
          id: 'bad', family: :cross_border, iso_schema: 'x', xsd_path: 'x', namespace: 'x',
          features: SEPA::ProfileFeatures.default, validators: [].freeze,
          transaction_stages: [].freeze, payment_info_stages: [].freeze,
          group_header_stages: [].freeze
        )
      end.to raise_error(ArgumentError, /invalid family :cross_border/)
    end

    it 'rejects a stage list entry that does not respond to .call' do
      bogus_stage = Object.new
      expect do
        described_class.new(
          id: 'bad', family: :credit_transfer, iso_schema: 'x', xsd_path: 'x', namespace: 'x',
          features: SEPA::ProfileFeatures.default, validators: [].freeze,
          transaction_stages: [bogus_stage].freeze, payment_info_stages: [].freeze,
          group_header_stages: [].freeze
        )
      end.to raise_error(ArgumentError, /transaction_stages contains .* which does not respond to \.call/)
    end

    it 'rejects a missing id, and features that are not ProfileFeatures' do
      expect { base.with(id: nil) }.to raise_error(ArgumentError, /id must be a String, got nil/)
      expect { described_class.new(**base.to_h, features: { bic_tag: :BIC }) }.to raise_error(ArgumentError, /must be a SEPA::ProfileFeatures, got Hash/)
    end

    it 'rejects a validator that does not respond to .validate' do
      expect { base.with(validators: [Object.new]) }
        .to raise_error(ArgumentError, /validators contains .* which does not respond to \.validate/)
    end

    it 'rejects a validator given without an array' do
      expect { base.with(validators: validator_a) }.to raise_error(ArgumentError, /validators must be an Array, got SEPA::Rules::References/)
    end
  end
end

RSpec.describe SEPA::ProfileRegistry do
  # Snapshot the registry state before each example and restore it afterwards
  # so these tests don't clobber the global profile catalog used by other specs.
  around do |example|
    saved = described_class.instance_variable_get(:@profiles).dup
    described_class.instance_variable_set(:@profiles, {})
    example.run
  ensure
    described_class.instance_variable_set(:@profiles, saved)
  end

  let(:profile) do
    SEPA::Profile.new(
      id: 'test.profile',
      family: :credit_transfer,
      iso_schema: 'pain.001.001.09',
      xsd_path: 'iso/pain.001.001.09.xsd',
      namespace: 'urn:test',
      features: SEPA::ProfileFeatures.default,
      validators: [].freeze,
      transaction_stages: [].freeze,
      payment_info_stages: [].freeze,
      group_header_stages: [].freeze
    )
  end

  it 'registers a profile and retrieves it by id' do
    described_class.register(profile)
    expect(described_class['test.profile']).to equal(profile)
  end

  it 'raises ArgumentError for unknown ids' do
    expect { described_class['nope'] }.to raise_error(ArgumentError, /Unknown profile/)
  end

  it 'lists all registered profiles' do
    described_class.register(profile)
    expect(described_class.all).to contain_exactly(profile)
  end

  it 'is idempotent when the same Profile object is registered twice' do
    described_class.register(profile)
    expect { described_class.register(profile) }.not_to raise_error
  end

  it 'raises when a different profile is registered under an existing id' do
    described_class.register(profile)
    duplicate = profile.with(namespace: 'urn:other')
    expect { described_class.register(duplicate) }
      .to raise_error(ArgumentError, /already registered/)
  end

  describe '.set_country_default' do
    let(:dd_profile) do
      SEPA::Profile.new(
        id: 'test.dd', family: :direct_debit, iso_schema: 'pain.008.001.08',
        xsd_path: 'iso/pain.008.001.08.xsd', namespace: 'urn:test',
        features: SEPA::ProfileFeatures.default, validators: [].freeze, transaction_stages: [].freeze,
        payment_info_stages: [].freeze, group_header_stages: [].freeze
      )
    end

    it 'raises when the profile family does not match the requested family' do
      expect do
        described_class.set_country_default(family: :credit_transfer, country: :xx,
                                            version: :latest, profile: dd_profile)
      end.to raise_error(ArgumentError, /profile "test\.dd" is for family :direct_debit, not :credit_transfer/)
    end
  end

  describe '.recommended' do
    # Save/restore the two registry maps this describe block mutates.
    around do |example|
      saved_defaults = described_class.instance_variable_get(:@country_defaults)
      saved_known = described_class.instance_variable_get(:@known_countries)
      example.run
    ensure
      described_class.instance_variable_set(:@country_defaults, saved_defaults)
      described_class.instance_variable_set(:@known_countries, saved_known)
    end

    it 'raises ArgumentError for an unknown family' do
      expect do
        SEPA::ProfileRegistry.recommended(family: :cross_border, country: :fr)
      end.to raise_error(ArgumentError, /Unknown family: :cross_border/)
    end

    it 'raises ArgumentError when the family has no default profiles registered at all' do
      # Synthetic defaults: only :credit_transfer is populated, :fr has an
      # entry, but no :nil fallback. Querying country :xx (in the
      # allow-list but not in the per-country hash) falls through to nil
      # which is also absent → "No default profiles registered".
      described_class.instance_variable_set(
        :@country_defaults, credit_transfer: { fr: { latest: :dummy } }
      )
      described_class.instance_variable_set(:@known_countries, Set.new(%i[fr xx]))

      expect do
        SEPA::ProfileRegistry.recommended(family: :credit_transfer, country: :xx)
      end.to raise_error(ArgumentError, /No default profiles registered for family=:credit_transfer/)
    end
  end
end

RSpec.describe SEPA::ProfileRegistry, '.all' do
  let(:charset_by_prefix) do
    {
      'iso.pain.001.002' => SEPA::Charset::EPC, 'iso.pain.001.003' => SEPA::Charset::EPC,
      'iso.pain.008.002' => SEPA::Charset::EPC, 'iso.pain.008.003' => SEPA::Charset::EPC,
      'iso.' => SEPA::Charset::ISO, 'epc.' => SEPA::Charset::EPC, 'cfonb.' => SEPA::Charset::EPC,
      'nl.' => SEPA::Charset::EPC, 'gb.' => SEPA::Charset::EPC, 'dk.' => SEPA::Charset::DK,
      'at.' => SEPA::Charset::AT, 'sps.' => SEPA::Charset::SPS
    }
  end

  it 'gives every registered profile the charset of its family' do
    profiles = described_class.all
    expect(profiles.size).to be > 40

    profiles.each do |profile|
      expected = charset_by_prefix.find { |prefix, _| profile.id.start_with?(prefix) }&.last

      expect(profile.features.charset).to eq(expected), "#{profile.id} uses #{profile.features.charset.id}"
    end
  end
end
