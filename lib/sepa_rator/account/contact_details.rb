# frozen_string_literal: true

module SEPA
  class ContactDetails
    include ActiveModel::Model
    include CharsetApplicable
    include EntriesValidation
    extend Converter

    convert :name, :phone_number, :mobile_number, :fax_number,
            :email_purpose, :job_title, :responsibility, :department, to: :text
    convert :name_prefix, :preferred_method, to: :code
    convert :email_address, :url_address, to: :verbatim
    # Array<Hash{channel_type:, id:}>
    convert :other_contacts, to: :nested

    validate { each_entry(:other_contacts, %i[channel_type id]) }
  end
end
