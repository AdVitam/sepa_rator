# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Rules do
  def transfer(profile, attributes) = credit_transfer_message(profile: profile).add_transaction(credit_transfer_transaction(attributes))
  def write(profile, account) = build_ct(profile, account) { |sct| sct.add_transaction(credit_transfer_transaction) }.to_xml
  def collect(profile, attributes) = direct_debit_message(profile: profile).add_transaction(direct_debit_transaction(attributes))

  shared_examples 'a payment rule' do |action, accepted:, rejected:|
    accepted.each do |attributes|
      it("accepts #{attributes}") { expect { public_send(action, profile, attributes) }.not_to raise_error }
    end

    rejected.each do |attributes, message|
      it("rejects #{attributes}") { expect { public_send(action, profile, attributes) }.to raise_error(SEPA::ValidationError, message) }
    end
  end

  %w[epc.sct.09 cfonb.sct.09 es.sct.09 be.sct.09 dk.sct.09.gbic5 at.sct.09 epc.sct.03 iso.pain.001.003.03].each do |id|
    describe "SEPA credit transfer in #{id}" do
      let(:profile) { SEPA::ProfileRegistry[id] }

      it_behaves_like 'a payment rule', :transfer,
                      accepted: [{}, { charge_bearer: 'SLEV' }, { local_instrument: 'INST' }, { amount: '0.01' }, { amount: '999999999.99' }],
                      rejected: {
                        { currency: 'CHF', service_level: 'SEPA' } => /currency "CHF" is not allowed, expected "EUR"/,
                        { service_level: 'URGP' } => /service_level "URGP" is not allowed, expected "SEPA"/,
                        { service_level: nil } => /service_level nil is not allowed/,
                        { local_instrument: 'ITP' } => /local_instrument "ITP" is not allowed, expected nil or "INST"/,
                        { charge_bearer: 'SHAR' } => /charge_bearer "SHAR" is not allowed/,
                        { clearing_id: '12345' } => /clearing_id "12345" is not allowed/,
                        { amount: '1000000000' } => /amount 1000000000\.0 is not allowed, expected 0\.01\.\.999999999\.99/
                      }
    end
  end

  %w[epc.sdd.08 cfonb.sdd.08 es.sdd.08 be.sdd.08 dk.sdd.08.gbic5 at.sdd.08 sps.sdd.08 gb.sdd.08 iso.pain.008.003.02].each do |id|
    describe "SEPA direct debit in #{id}" do
      let(:profile) { SEPA::ProfileRegistry[id] }

      it_behaves_like 'a payment rule', :collect,
                      accepted: [{}, { local_instrument: 'B2B' }, { charge_bearer: 'SLEV' }, { sequence_type: 'RCUR' }, { sequence_type: 'FNAL' }],
                      rejected: {
                        { currency: 'CHF' } => /currency "CHF" is not allowed/,
                        { local_instrument: 'COR1' } => /local_instrument "COR1" is not allowed/,
                        { sequence_type: 'RPRE' } => /sequence_type "RPRE" is not allowed/,
                        { instruction_priority: 'HIGH' } => /instruction_priority "HIGH" is not allowed/,
                        { charge_bearer: 'SHAR' } => /charge_bearer "SHAR" is not allowed/,
                        { amount: '1000000000' } => /amount/
                      }
    end
  end

  it 'takes the local instrument SDCL in ES only' do
    ids = %w[epc.sct.09 cfonb.sct.09 be.sct.09 dk.sct.09.gbic5 at.sct.09 gb.sct.09 sps.sct.09]

    ids.each do |id|
      expect { transfer(SEPA::ProfileRegistry[id], local_instrument: 'SDCL') }
        .to raise_error(SEPA::ValidationError, /local_instrument "SDCL" is not allowed/)
    end
  end

  { 'es.sct.09' => { local_instrument: 'SDCL' }, 'at.sct.09' => { service_level: 'SDVA' } }.each do |id, same_day|
    describe "same-day transfer in #{id}" do
      let(:profile) { SEPA::ProfileRegistry[id] }

      it_behaves_like 'a payment rule', :transfer,
                      accepted: [same_day, { **same_day, charge_bearer: 'SLEV' }, { **same_day, amount: '999999999.99' }],
                      rejected: {
                        { **same_day, charge_bearer: 'SHAR' } => /charge_bearer "SHAR" is not allowed/,
                        { **same_day, clearing_id: '12345' } => /clearing_id "12345" is not allowed/,
                        { **same_day, amount: '1000000000' } => /amount 1000000000\.0 is not allowed/
                      }
    end
  end

  it 'lets ES mix SDCL with ordinary transfers, not with instant ones' do
    [SEPA::Profiles::ES::SCT_03, SEPA::Profiles::ES::SCT_09, SEPA::Profiles::ES::SCT_13].each do |profile|
      message = lambda do |instruments|
        build_ct(profile) { |sct| instruments.each { |instrument| sct.add_transaction(credit_transfer_transaction(local_instrument: instrument)) } }
      end

      xml = message.call([nil, 'SDCL']).to_xml
      expect(xml).to validate_against(profile.xsd_path)
      expect(xml).to have_xml('//PmtInf/PmtTpInf/LclInstrm/Cd', 'SDCL')
      expect { message.call(%w[SDCL INST]).to_xml }.to raise_error(SEPA::ValidationError, /instant and ordinary transfers must not be mixed/)
    end
  end

  it 'refuses to mix instant and ordinary transfers in DK and ES only' do
    message = lambda do |profile, instruments|
      build_ct(profile) { |sct| instruments.each { |instrument| sct.add_transaction(credit_transfer_transaction(local_instrument: instrument)) } }
    end

    homogeneous = [[nil, nil], %w[INST INST]]
    profiles = [SEPA::Profiles::DK, SEPA::Profiles::ES].flat_map { |layer| layer.constants.grep(/\ASCT_/).map { |name| layer.const_get(name) } }
    expect(profiles.size).to eq(6)
    profiles.each do |profile|
      expect { message.call(profile, [nil, 'INST']).to_xml }.to raise_error(SEPA::ValidationError, /\[#{profile.id}\] instant and ordinary transfers must not be mixed/)
      homogeneous.each { |instruments| expect(message.call(profile, instruments).to_xml).to validate_against(profile.xsd_path) }
    end
    [SEPA::Profiles::EPC::SCT_09, SEPA::Profiles::CFONB::SCT_09].each do |profile|
      expect(message.call(profile, [nil, 'INST']).to_xml.scan('<PmtInf>').size).to eq(2)
    end
  end

  it 'names the profile in the error' do
    expect { transfer(SEPA::Profiles::EPC::SCT_09, currency: 'CHF') }.to raise_error(SEPA::ValidationError, /\A\[epc\.sct\.09\] /)
  end

  it 'leaves the amount to the schema outside the SEPA scheme' do
    sct = build_ct(SEPA::Profiles::ISO::SCT_09) { |m| m.add_transaction(credit_transfer_transaction(currency: 'CHF', amount: '1000000000.00')) }

    expect(sct.to_xml).to have_xml('//CdtTrfTxInf/Amt/InstdAmt', '1000000000.00')
  end

  it 'runs on the message in to_xml, once the caller could set everything' do
    rule = Class.new do
      def validate(record, _profile)
        raise SEPA::ValidationError, 'wrong prefix' if record.is_a?(SEPA::Message) && !record.message_identification.start_with?('ACME')
      end
    end
    profile = SEPA::Profiles::EPC::SCT_09.with(id: 'test.prefix', validators: [rule.new])
    sct = build_ct(profile) { |m| m.add_transaction(credit_transfer_transaction) }

    expect { sct.to_xml }.to raise_error(SEPA::ValidationError, 'wrong prefix')
    sct.message_identification = 'ACME-1'
    expect { sct.to_xml }.not_to raise_error
  end

  it 'receives a transaction it cannot modify' do
    rule = Class.new { def validate(record, _profile) = record.is_a?(SEPA::Transaction) && record.amount = 1 }
    profile = SEPA::Profiles::EPC::SCT_09.with(id: 'test.modifier', validators: [rule.new])

    expect { build_ct(profile) { |m| m.add_transaction(credit_transfer_transaction) } }.to raise_error(FrozenError)
  end

  it 'has schemes nobody can widen for every profile' do
    schemes = [SEPA::Rules::Payment::SEPA_TRANSFER, SEPA::Rules::Payment::SEPA_COLLECTION, SEPA::Profiles::GB::GBP,
               SEPA::Profiles::AT::SAME_DAY, SEPA::Profiles::ES::SAME_DAY,
               SEPA::Profiles::SPS::SEPA_PAYMENT, SEPA::Profiles::SPS::DOMESTIC_PAYMENT, SEPA::Profiles::SPS::DOMESTIC_INSTANT]

    expect(schemes.flat_map { |scheme| [scheme, *scheme.values] }).to all(be_frozen)
  end

  it 'rejects a scheme whose values are not a list or a range' do
    [{ currency: 'EUR' }, { currency: nil }, %w[EUR]].each do |scheme|
      expect { SEPA::Rules::Payment.new(SEPA::Rules::Payment::SEPA_TRANSFER, scheme) }.to raise_error(ArgumentError, /a scheme maps each field/)
    end
  end

  it 'refuses a transaction to which a custom validator adds an error' do
    rule = Class.new { def validate(record, _profile) = record.is_a?(SEPA::Transaction) && record.errors.add(:reference, 'is required') }
    sct = credit_transfer_message(profile: SEPA::Profiles::EPC::SCT_09.with(id: 'test.errors', validators: [rule.new]))

    expect { sct.add_transaction(credit_transfer_transaction) }.to raise_error(SEPA::ValidationError, 'Reference is required')
    expect(sct.transactions).to be_empty
  end

  it 'makes the message invalid when the account no longer fits the profile' do
    sct = build_ct(SEPA::Profiles::EPC::SCT_09) { |message| message.add_transaction(credit_transfer_transaction) }
    sct.account.name = '«»'

    expect(sct).not_to be_valid
    expect { sct.to_xml }.to raise_error(SEPA::ValidationError)
  end

  it 'makes the message invalid when it breaks a rule of the profile' do
    sct = build_ct(SEPA::Profiles::EPC::SCT_09, clearing_id: '99001') { |message| message.add_transaction(credit_transfer_transaction) }

    expect(sct).not_to be_valid
    expect(sct.errors[:base]).to eq(['[epc.sct.09] account.clearing_id is not allowed, use the bic'])
  end

  it 'reports a malformed account without running the rules on it' do
    sct = build_ct(SEPA::Profiles::EPC::SCT_09, address: '1 rue de Rivoli') { |message| message.add_transaction(credit_transfer_transaction) }

    expect(sct).not_to be_valid
    expect(sct.errors.full_messages).to eq(['Account Address must be a SEPA::Address, not String'])
  end

  it 'refuses a national bank code for the creditor of a SEPA direct debit' do
    other = SEPA::CreditorAccount.new(name: 'Other', iban: 'CH9300762011623852957', clearing_id: '00762', creditor_identifier: SEPA::TestData::CREDITOR_IDENTIFIER)

    [SEPA::Profiles::EPC::SDD_08, SEPA::Profiles::SPS::SDD_08].each do |profile|
      expect { collect(profile, creditor_account: other) }.to raise_error(SEPA::ValidationError, /creditor_account\.clearing_id is not allowed/)
    end
  end

  it 'refuses the LEI of the bank of the creditor without its BIC' do
    lei = { agent_lei: SEPA::TestData::LEI }

    [SEPA::Profiles::EPC::SCT_09, SEPA::Profiles::GB::SCT_09].each do |profile|
      expect { transfer(profile, bic: nil, **lei) }.to raise_error(SEPA::ValidationError, /\] agent_lei requires the bic/)
      expect { transfer(profile, **lei) }.not_to raise_error
    end
  end

  describe 'references in every profile' do
    def written(profile, reference)
      message = if profile.family == :direct_debit
                  build_dd(profile) { |sdd| sdd.add_transaction(direct_debit_transaction(reference: reference)) }
                else
                  build_ct(profile) { |sct| sct.add_transaction(credit_transfer_transaction(reference: reference)) }
                end
      message.transactions.first.reference
    end

    iso, others = SEPA::ProfileRegistry.all.partition { |profile| profile.id.match?(/\Aiso\.pain\.00[18]\.001/) }

    iso.each do |profile|
      it("are left as they are in #{profile.id}") { expect(written(profile, 'Ré_1')).to eq('Ré_1') }
    end

    others.each do |profile|
      it("are converted in #{profile.id}") { expect(written(profile, 'Ré_1')).to eq('Re-1') }
    end

    iso.each do |profile|
      it("accept any slash in #{profile.id}") { expect(written(profile, 'A//B')).to eq('A//B') }
    end

    others.each do |profile|
      it "refuse a double slash in #{profile.id}" do
        expect { written(profile, 'A//B') }.to raise_error(SEPA::ValidationError, /reference must not start or end/)
      end
    end
  end

  describe SEPA::Rules::References do
    let(:profile) { SEPA::Profiles::EPC::SCT_09 }

    ['/REF', 'REF/', 'RE//F'].each do |value|
      it "rejects #{value} in every reference" do
        expect { transfer(profile, reference: value) }.to raise_error(SEPA::ValidationError, /reference must not start or end/)
        expect { transfer(profile, instruction: value) }.to raise_error(SEPA::ValidationError, /instruction must not/)
        expect { write(profile, initiating_party_identifier: value) }
          .to raise_error(SEPA::ValidationError, /account\.initiating_party_identifier must not/)
      end

      it "rejects #{value} as message_identification" do
        sct = build_ct(profile) { |m| m.add_transaction(credit_transfer_transaction) }
        sct.message_identification = value

        expect { sct.to_xml }.to raise_error(SEPA::ValidationError, /message_identification must not/)
      end
    end

    it 'checks the creditor identifier' do
      sdd = build_dd(SEPA::Profiles::EPC::SDD_08, creditor_identifier: 'NL53ZZZ//091734220000') { |m| m.add_transaction(direct_debit_transaction) }

      expect { sdd.to_xml }
        .to raise_error(SEPA::ValidationError, /account\.creditor_identifier must not/)
    end

    it 'checks the mandate references and the creditor identifiers of a transaction' do
      account = SEPA::CreditorAccount.new(name: 'Other', iban: 'NL08RABO0135742099', creditor_identifier: 'NL53ZZZ//091734220000')
      former = SEPA::CreditorAccount.new(creditor_identifier: 'NL53ZZZ//091734220000')

      { mandate_id: 'M//1', original_mandate_id: '/M', creditor_account: account, original_creditor_account: former }.each do |field, value|
        expect { collect(SEPA::Profiles::EPC::SDD_08, field => value) }.to raise_error(SEPA::ValidationError, /#{field}(\.creditor_identifier)? must not/)
      end
    end

    it 'checks the mandate reference of a credit transfer' do
      expect { transfer(SEPA::Profiles::EPC::SCT_13, credit_transfer_mandate_id: 'M//1') }
        .to raise_error(SEPA::ValidationError, /credit_transfer_mandate_id must not/)
    end

    it 'accepts a slash inside a reference, and anything in a creditor reference' do
      expect { transfer(profile, reference: 'A/B', remittance_information: nil, structured_remittance_information: 'A//B') }.not_to raise_error
      expect { collect(SEPA::Profiles::EPC::SDD_08, mandate_id: 'M/1') }.not_to raise_error
    end
  end

  describe SEPA::Rules::PayerAddress do
    let(:address) { SEPA::Address.new(country_code: 'FR', address_line1: '1 rue de Rivoli') }

    let(:ibans) do
      { 'FR' => 'FR7630006000011234567890189', 'DE' => 'DE21500500009876543210', 'MC' => 'MC5811222000010123456789030',
        'CH' => 'CH9300762011623852957', 'GB' => 'GB29NWBK60161331926819', 'LI' => 'LI21088100002324013AA' }
    end

    payments = { %w[FR DE] => false, %w[LI DE] => false, %w[FR MC] => false, %w[MC FR] => false, %w[MC MC] => false,
                 %w[FR CH] => true, %w[CH DE] => true, %w[GB GB] => true, %w[MC DE] => true, %w[DE MC] => true, %w[LI CH] => true }

    def debit(profile, own, other, attributes = {})
      build_dd(profile, iban: own, bic: nil) { |m| m.add_transaction(direct_debit_transaction(iban: other, bic: nil, **attributes)) }
    end

    def credit(profile, own, other, account = {})
      build_ct(profile, iban: own, bic: nil, **account) { |m| m.add_transaction(credit_transfer_transaction(iban: other, bic: nil)) }
    end

    payments.each do |(own, other), required|
      it "#{required ? 'requires' : 'does not require'} the address of the payer between #{own} and #{other}" do
        messages = { debtor_address: debit(SEPA::Profiles::EPC::SDD_08, *ibans.values_at(own, other)),
                     'account.address': credit(SEPA::Profiles::CFONB::SCT_09, *ibans.values_at(own, other)) }

        messages.each do |field, message|
          expect(message.valid?).to be(!required)
          expect(message.errors[:base]).to eq(required ? ["[#{message.profile.id}] #{field} is required: a bank of transaction 1 is outside the EEA"] : [])
        end
      end
    end

    it 'accepts the payment once the payer has an address' do
      expect(debit(SEPA::Profiles::EPC::SDD_08, *ibans.values_at('FR', 'CH'), debtor_address: address).to_xml).to have_xml('//Dbtr/PstlAdr/Ctry', 'FR')
      expect(credit(SEPA::Profiles::CFONB::SCT_09, *ibans.values_at('FR', 'CH'), address: address).to_xml).to have_xml('//Dbtr/PstlAdr/Ctry', 'FR')
    end

    it 'names the transaction, and reads the account that receives the money' do
      swiss = SEPA::CreditorAccount.new(name: 'Other', iban: ibans['CH'], creditor_identifier: SEPA::TestData::CREDITOR_IDENTIFIER)
      sdd = build_dd(SEPA::Profiles::EPC::SDD_08) do |message|
        message.add_transaction(direct_debit_transaction)
        message.add_transaction(direct_debit_transaction(creditor_account: swiss))
      end

      expect { sdd.to_xml }.to raise_error(SEPA::ValidationError, /debtor_address is required: a bank of transaction 2 is outside the EEA/)
    end

    it 'applies to every SEPA direct debit, and to the credit transfers of the guides that ask for it' do
      profiles = SEPA::ProfileRegistry.all.reject { |profile| profile.id.start_with?('iso.pain.001.001', 'iso.pain.008.001') }
      refusing = profiles.reject do |profile|
        message = profile.family == :direct_debit ? debit(profile, *ibans.values_at('CH', 'CH')) : credit(profile, *ibans.values_at('DE', 'CH'))
        message.valid?
      end

      expect(refusing.map(&:id)).to match_array(profiles.map(&:id).grep(/\.sdd\.|pain\.008|\A(cfonb|es)\./))
    end
  end

  describe SEPA::Rules::BelgianReference do
    def remittance(reference, issuer = nil)
      { remittance_information: nil, structured_remittance_information: reference, structured_remittance_issuer: issuer }
    end

    let(:transfers) { [SEPA::Profiles::BE::SCT_03, SEPA::Profiles::BE::SCT_09, SEPA::Profiles::BE::SCT_13] }
    let(:collections) { [SEPA::Profiles::BE::SDD_02, SEPA::Profiles::BE::SDD_08, SEPA::Profiles::BE::SDD_12] }

    def refusing(profiles, attributes)
      profiles.reject do |profile|
        profile.family == :direct_debit ? collect(profile, attributes) : transfer(profile, attributes)
        true
      rescue SEPA::ValidationError
        false
      end
    end

    %w[010806817183 000000009797].each do |reference|
      it("accepts the BBA reference #{reference} in every BE profile") do
        expect(refusing(transfers + collections, remittance(reference, 'BBA'))).to be_empty
      end
    end

    %w[+++010/8068/17183+++ 010806817184 000000009700 10806817183 0108068171830 RF18539007547034].each do |reference|
      it("refuses the BBA reference #{reference} in every BE profile") do
        expect(refusing(transfers + collections, remittance(reference, 'BBA'))).to eq(transfers + collections)
      end
    end

    [nil, 'ACME'].each do |issuer|
      it("refuses the issuer #{issuer.inspect} in v08 and v12 direct debits only") do
        expect(refusing(transfers + collections, remittance('RF18539007547034', issuer))).to eq(collections.drop(1))
      end
    end

    it 'names the field and the expected values' do
      expect { collect(SEPA::Profiles::BE::SDD_08, remittance('RF18539007547034')) }
        .to raise_error(SEPA::ValidationError, '[be.sdd.08] structured_remittance_issuer nil is not allowed, expected "BBA" or "ISO"')
      expect { transfer(SEPA::Profiles::BE::SCT_09, remittance('123', 'BBA')) }
        .to raise_error(SEPA::ValidationError, /\A\[be\.sct\.09\] structured_remittance_information is not a valid BBA reference/)
    end

    it 'accepts an ISO reference, a free text and none' do
      [remittance('RF18539007547034', 'ISO'), { remittance_information: 'Invoice 1' }, { remittance_information: nil }].each do |attributes|
        expect(refusing(transfers + collections, attributes)).to be_empty
      end
    end

    it 'writes the block of the Febelfin guide' do
      sdd = build_dd(SEPA::Profiles::BE::SDD_08) { |m| m.add_transaction(direct_debit_transaction(remittance('010806817183', 'BBA'))) }

      expect(sdd.to_xml).to have_xml('//CdtrRefInf/Tp/CdOrPrtry/Cd', 'SCOR')
      expect(sdd.to_xml).to have_xml('//CdtrRefInf/Tp/Issr', 'BBA')
      expect(sdd.to_xml).to have_xml('//CdtrRefInf/Ref', '010806817183')
    end

    it 'does not apply elsewhere' do
      expect { collect(SEPA::Profiles::EPC::SDD_08, remittance('123', 'BBA')) }.not_to raise_error
    end
  end

  describe SEPA::Rules::PostalAddress do
    let(:without_town) { { country_code: 'FR', street_name: 'rue de Rivoli' } }

    it 'checks the account, the counterparty and the creditor override' do
      expect { write(SEPA::Profiles::CFONB::SCT_09, address: SEPA::Address.new(without_town)) }
        .to raise_error(SEPA::ValidationError, /account\.address must include town_name/)
      expect { transfer(SEPA::Profiles::CFONB::SCT_09, creditor_address: SEPA::Address.new(without_town)) }
        .to raise_error(SEPA::ValidationError, /creditor_address must include town_name/)

      override = SEPA::CreditorAccount.new(name: 'Creditor Inc.', bic: 'RABONL2U', iban: 'NL08RABO0135742099',
                                           creditor_identifier: 'NL53ZZZ091734220000', address: SEPA::Address.new(without_town))
      expect { collect(SEPA::Profiles::CFONB::SDD_08, creditor_account: override) }
        .to raise_error(SEPA::ValidationError, /creditor_account\.address must include town_name/)

      former = SEPA::CreditorAccount.new(name: 'Former', address: SEPA::Address.new(without_town))
      expect { collect(SEPA::Profiles::CFONB::SDD_08, original_creditor_account: former) }
        .to raise_error(SEPA::ValidationError, /original_creditor_account\.address must include town_name/)
    end

    it 'requires the town of a hybrid address where unstructured ones are accepted' do
      unstructured = { country_code: 'FR', address_line1: '1 rue de Rivoli' }
      [SEPA::Profiles::CFONB::SCT_09, SEPA::Profiles::EPC::SCT_09].each do |profile|
        expect { transfer(profile, creditor_address: SEPA::Address.new(unstructured)) }.not_to raise_error
        expect { transfer(profile, creditor_address: SEPA::Address.new(post_code: '75001', **unstructured)) }
          .to raise_error(SEPA::ValidationError, /creditor_address must include town_name/)
        expect { transfer(profile, creditor_address: SEPA::Address.new(country_code: 'FR')) }
          .to raise_error(SEPA::ValidationError, /creditor_address must include town_name/)
      end
    end
  end
end
