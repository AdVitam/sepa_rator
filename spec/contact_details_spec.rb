# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::ContactDetails do
  describe :initialize do
    it 'creates valid contact details with basic fields' do
      cd = SEPA::ContactDetails.new(
        name: 'John Doe',
        phone_number: '+49123456789',
        email_address: 'john@example.com'
      )
      expect(cd).to be_valid
    end

    it 'creates valid contact details with all fields' do
      cd = SEPA::ContactDetails.new(
        name_prefix: 'MIST',
        name: 'John Doe',
        phone_number: '+49123456789',
        mobile_number: '+49170123456',
        fax_number: '+49987654321',
        url_address: 'https://example.com',
        email_address: 'john@example.com',
        email_purpose: 'BUSI',
        job_title: 'CFO',
        responsibility: 'Payments',
        department: 'Finance',
        other_contacts: [{ channel_type: 'SKPE', id: 'john.doe' }],
        preferred_method: 'MAIL'
      )
      expect(cd).to be_valid
    end

    it 'is valid with no fields set' do
      cd = SEPA::ContactDetails.new
      expect(cd).to be_valid
    end
  end

  describe :other_contacts do
    it 'accepts valid other_contacts' do
      cd = SEPA::ContactDetails.new(other_contacts: [{ channel_type: 'SKPE', id: 'user123' }])
      expect(cd).to be_valid
    end

    it 'accepts other_contacts without id' do
      cd = SEPA::ContactDetails.new(other_contacts: [{ channel_type: 'SKPE' }])
      expect(cd).to be_valid
    end

    it 'does not accept non-Array' do
      cd = SEPA::ContactDetails.new(other_contacts: 'invalid')
      expect(cd).not_to be_valid
      expect(cd.errors[:other_contacts]).to include('must be an Array')
    end

    it 'drops the blank ids and the empty entries' do
      cd = SEPA::ContactDetails.new(other_contacts: [{ channel_type: 'SKPE', id: ' ' }, { channel_type: nil, id: '' }])
      expect(cd).to be_valid
      expect(cd.other_contacts).to eq([{ channel_type: 'SKPE' }])
    end

    it 'names the unknown keys, which would be lost' do
      cd = SEPA::ContactDetails.new(other_contacts: [{ channel_type: 'SKPE', identifier: 'user123' }])
      expect(cd.errors_on(:other_contacts)).to eq(['entry 0 has unknown keys: identifier'])
    end

    it 'validates multiple entries independently' do
      cd = SEPA::ContactDetails.new(other_contacts: [
                                      { channel_type: 'SKPE', id: 'valid' },
                                      'user123'
                                    ])
      expect(cd.errors_on(:other_contacts)).to eq(['entry 1 must be a Hash'])
    end
  end
end
