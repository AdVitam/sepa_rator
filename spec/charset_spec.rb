# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SEPA::Charset do
  shared_examples 'a conversion table' do |charset, table|
    table.each do |input, output|
      it "converts #{input.inspect} to #{output.inspect}" do
        expect(charset.text(input)).to eq(output)
      end
    end
  end

  shared_examples 'a restricted charset' do |charset, repertoire|
    it 'leaves its own repertoire untouched' do
      expect(charset.text(repertoire)).to eq(repertoire)
    end

    it 'converts any character to its own repertoire' do
      codepoints = [*0x20..0x2FFF, *0xFB00..0xFFFD, *0x1F300..0x1F6FF]
      outputs = codepoints.filter_map { |codepoint| charset.text([codepoint].pack('U')) }

      expect(outputs.join.chars.uniq - repertoire.chars).to be_empty
    end

    it 'restricts identifiers to the EPC character set' do
      expect(charset.identifier("abc-ABC-0123- ':?,-(+.)/")).to eq("abc-ABC-0123- ':?,-(+.)/")
      expect(charset.identifier('Réf_é ü&;№')).to eq('Ref-e u+,.')
      expect(charset.identifier('Щ–θ')).to eq('SHT-th')
      expect(charset.identifier('«»')).to eq('')
      expect(charset.identifier(nil)).to be_nil
    end
  end

  describe '.sanitize' do
    it 'does not touch nil' do
      expect(described_class.sanitize(nil)).to be_nil
    end

    it 'converts non-string values to a string' do
      expect(described_class.sanitize(1234)).to eq('1234')
    end

    it 'returns an equal string for already valid ASCII' do
      expect(described_class.sanitize("abc-ABC-0123- ':?,-(+.)/")).to eq("abc-ABC-0123- ':?,-(+.)/")
    end

    it 'empties a blank text' do
      expect(described_class.sanitize('')).to eq('')
      expect(described_class.sanitize(" \n\t\x00 ")).to eq('')
    end

    it 'keeps any Unicode text' do
      expect(described_class.sanitize('José 你好 мир')).to eq('José 你好 мир')
    end

    it 'collapses newlines and tabs to one space and strips' do
      expect(described_class.sanitize("\none\n\ntwo\tthree\n")).to eq('one two three')
    end

    it 'removes NUL and C0 control characters' do
      expect(described_class.sanitize("test\x00in\x01jection")).to eq('testinjection')
    end

    it 'reads a binary string as UTF-8' do
      expect(described_class.sanitize('Müller'.b)).to eq('Müller')
    end

    it 'removes the noncharacters XML forbids' do
      expect(described_class.sanitize("a\uFFFEb\uFFFF")).to eq('ab')
    end

    it 'marks invalid UTF-8 bytes' do
      result = described_class.sanitize((+"abc\xFF").force_encoding('UTF-8'))

      expect(result).to eq("abc\uFFFD")
      expect(result).to be_valid_encoding
      expect(result.encoding).to eq(Encoding::UTF_8)
    end

    it 'transcodes ISO-8859-1 input' do
      result = described_class.sanitize((+"Stra\xDFe").force_encoding('ISO-8859-1'))

      expect(result).to eq('Straße')
      expect(result.encoding).to eq(Encoding::UTF_8)
    end
  end

  describe 'constants' do
    it 'are frozen with distinct Symbol ids' do
      charsets = [described_class::ISO, described_class::EPC, described_class::DK,
                  described_class::AT, described_class::SPS]

      expect(charsets).to all(be_frozen)
      expect(charsets.map(&:id)).to eq(%i[iso epc dk at sps])
    end
  end

  describe 'ISO' do
    subject(:charset) { described_class::ISO }

    it 'leaves any text as is' do
      [
        'José García & Co.', '10€ info@x.de a_b "=<>!', '你好 мир Γειά 😀', "Mu\u0308ller", "a\u200Db\u202Fc\u00AD", 'ﬁ « ’ »',
        '<script>alert(1)</script>', 'test]]><![CDATA[injected', 'a&#x0;b&#60;c'
      ].each do |value|
        expect(charset.text(value)).to eq(value)
        expect(charset.identifier(value)).to eq(value)
      end
    end

    it 'replaces invalid bytes with a dot' do
      expect(charset.text("abc\xFF")).to eq('abc.')
      expect(charset.identifier("abc\xFF")).to eq('abc.')
    end

    it 'sanitizes like Charset.sanitize' do
      expect(charset.text("one\ntwo\x00")).to eq('one two')
      expect(charset.identifier("Réf_é\n1")).to eq('Réf_é 1')
      expect(charset.text(" \n")).to eq('')
      expect(charset.identifier(nil)).to be_nil
    end
  end

  describe 'EPC' do
    it_behaves_like 'a restricted charset', described_class::EPC, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 /?:().,'+-"

    it_behaves_like 'a conversion table', described_class::EPC, {
      # Greek
      'Α Β Γ Δ Ε Ζ Η Θ Ι Κ Λ Μ Ν Ξ Ο Π Ρ Σ Τ Υ Φ Χ Ψ Ω' => 'A V G D E Z I TH I K L M N X O P R S T Y F CH PS O',
      'α β γ δ ε ζ η θ ι κ λ μ ν ξ ο π ρ σ τ υ φ χ ψ ω' => 'a v g d e z i th i k l m n x o p r s t y f ch ps o',
      'ς' => 's',
      'Ά Έ Ή Ί Ό Ύ Ώ Ϊ Ϋ' => 'A E I I O Y O I Y',
      'ά έ ή ί ό ύ ώ ϊ ϋ ΐ ΰ' => 'a e i i o y o i y i y',
      'Γεώργιος Παπαδόπουλος' => 'Georgios Papadopoylos',
      # Bulgarian
      'А Б В Г Д Е Ж З И Й К Л М Н О П Р С Т У Ф Х Ц Ч Ш Щ Ъ Ь Ю Я' =>
        'A B V G D E ZH Z I Y K L M N O P R S T U F H TS CH SH SHT A Y YU YA',
      'а б в г д е ж з и й к л м н о п р с т у ф х ц ч ш щ ъ ь ю я' =>
        'a b v g d e zh z i y k l m n o p r s t u f h ts ch sh sht a y yu ya',
      "\u0418\u0306 \u0438\u0306 \u040D \u045D" => 'Y y I i',
      'Кънчо Щерев' => 'Kancho SHTerev',
      # Latin
      'José García & Co.' => 'Jose Garcia + Co.',
      "Mu\u0308ller" => 'Muller',
      'àâéèêëïîôùûüÿçáíóúñÑÜÖÄ' => 'aaeeeeiiouuuycaiounNUOA',
      'Æ æ Œ œ Ø ø Ł ł Đ đ Þ þ Ð ð ß ẞ ı' => 'A a O o O o L l D d T t D d s S i',
      'Ħ ħ Ĳ ĳ Ŀ ŀ Ŧ ŧ' => 'H h I i L l T t',
      'a ĸ Ŋ ŋ ŉ ſ' => 'a . . . . .',
      'ﬀ ﬁ ﬂ ﬃ ﬄ ﬅ ﬆ' => 'ff fi fl ffi ffl st st',
      # Punctuation
      '[a] {b} c\\d|e' => '(a) (b) c/d/e',
      '~ _ ` ; ¿ € @ &' => "- - ' , ? E (at) +",
      '" * $ % # < > = ! ^ § °' => '. . . . . . . . . . . .',
      'L’Été ‘x’' => "L'Ete 'x'",
      'a – b — c…' => 'a - b - c.',
      '«Dupont» “Fils”' => 'Dupont Fils',
      '„Müller“ ‚a‘ ‹b›' => "Muller 'a' 'b'",
      "Jean\u2011Pierre a\u2010b \u22125 O\u02BCNeil" => "Jean-Pierre a-b -5 O'Neil",
      "a\u00A0b\u202Fc\u2009d\u3000e\u2028f" => 'a b c d e f',
      '<script>alert(1)</script>' => '.script.alert(1)./script.',
      # Characters without equivalent
      'A 你好 😀 ™' => 'A .. . .',
      # Invisible characters
      "a\u200Db\u200Bc\uFEFFd\u00ADe\u0085f" => 'abcdef',
      "\u0301a x\u0333 ❤\uFE0F" => 'a x .',
      # Blank results
      '«»' => '',
      '王小明' => '',
      'أحمد - محمد' => '',
      "\u200B" => '',
      "\u00A0\u202F" => '',
      nil => nil,
      # Sanitized first
      "one\ntwo\n" => 'one two',
      1234 => '1234'
    }

    it 'converts frequent characters the same way when called from several threads' do
      charset = described_class.new(:test, described_class::EPC_BODY)
      outputs = Array.new(8) { Thread.new { charset.text('Щ θ é ’ 你') } }.map(&:value)

      expect(outputs).to all(eq("SHT th e ' ."))
    end
  end

  describe 'DK' do
    it_behaves_like 'a restricted charset', described_class::DK, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ÄäÖöÜüß&*$%/?:().,'+-"

    it_behaves_like 'a conversion table', described_class::DK, {
      'José García & Co.' => 'Jose Garcia & Co.',
      "Mu\u0308ller A\u0308 o\u0308" => 'Müller Ä ö',
      '10€ info@bundesbank.de abc_def' => '10E info(at)bundesbank.de abc-def',
      'Щ Ά ’ ﬁ Å ø' => "SHT A ' fi A o",
      '"=<>!' => '.....'
    }
  end

  describe 'AT' do
    it_behaves_like 'a restricted charset', described_class::AT,
                    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 äöüßÄÖÜ&><\"|€$§%!=#~;*{}[]@\\_°^/?:().,'+-"

    it_behaves_like 'a conversion table', described_class::AT, {
      'José García & Co.' => 'Jose Garcia & Co.',
      "Mu\u0308ller A\u0308 o\u0308" => 'Müller Ä ö',
      'Щ Ά ’ ﬁ ` ¿ 你' => "SHT A ' fi ' ? ."
    }
  end

  describe 'SPS' do
    it_behaves_like 'a restricted charset', described_class::SPS,
                    [*0x21..0x7E, 0x20, *0xA0..0xAC, *0xAE..0x17F, *0x218..0x21B, 0x20AC].pack('U*')

    it_behaves_like 'a conversion table', described_class::SPS, {
      'José García & Co. Łódź' => 'José García & Co. Łódź',
      "Mu\u0308ller s\u0326 \u212B" => 'Müller ș Å',
      "\u01FE" => 'Ø',
      '« Щ Ά ’ ﬁ » 你' => "« SHT A ' fi » .",
      "a\u00ADb" => 'ab'
    }
  end
end
