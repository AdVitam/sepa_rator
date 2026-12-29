# frozen_string_literal: true

module SEPA
  module Builders
    class GroupHeader < Stage
      def call
        builder.GrpHdr do
          builder.MsgId(message.message_identification)
          builder.CreDtTm(message.creation_date_time)
          builder.NbOfTxs(message.transactions.length)
          builder.CtrlSum(XmlBuilder.format_amount(message.amount_total))
          builder.InitgPty { build_initiating_party(message.account) }
          build_initiation_source
        end
      end

      private

      def build_initiating_party(account)
        if profile.features.exclusive_initiating_party
          account.initiating_party_identifiers.empty? ? builder.Nm(account.name) : account.initiating_party_id(builder, profile)
        else
          builder.Nm(account.name)
          account.initiating_party_id(builder, profile)
          XmlBuilder.build_contact_details(builder, account.contact_details)
        end
      end

      def build_initiation_source
        return unless message.initiation_source_name

        builder.InitnSrc do
          builder.Nm(message.initiation_source_name)
          builder.Prvdr(message.initiation_source_provider) if message.initiation_source_provider
        end
      end
    end
  end
end
