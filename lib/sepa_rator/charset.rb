# frozen_string_literal: true

module SEPA
  # Characters outside the repertoire are converted with the EPC217-08 table, extended to
  # typographic characters and ligatures, then to their unaccented base letter, else to a dot.
  class Charset
    CONTROL_SPACES = /[\r\n\t]+/
    CONTROLS = /[\x00-\x1F\x7F\uFFFE\uFFFF]/
    # Stands for the bytes that are not valid in the encoding of the text.
    INVALID = "\uFFFD"
    UNWRITABLE = /[\x00-\x1F\x7F\uFFFD-\uFFFF]/
    ALPHANUMERIC = /[[:alnum:]]/
    ALPHANUMERIC_OR_INVALID = /[[:alnum:]\uFFFD]/
    INVISIBLES = /[\p{Mn}\p{Me}\p{Cf}\p{Cc}]/

    LATIN = {
      'ẞ' => 'S', 'Æ' => 'A', 'Œ' => 'O', 'Ø' => 'O', 'Ł' => 'L', 'Đ' => 'D', 'Þ' => 'T', 'Ð' => 'D',
      'Ħ' => 'H', 'Ĳ' => 'I', 'Ŀ' => 'L', 'Ŧ' => 'T'
    }.freeze

    GREEK = {
      'Α' => 'A', 'Β' => 'V', 'Γ' => 'G', 'Δ' => 'D', 'Ε' => 'E', 'Ζ' => 'Z', 'Η' => 'I', 'Θ' => 'TH',
      'Ι' => 'I', 'Κ' => 'K', 'Λ' => 'L', 'Μ' => 'M', 'Ν' => 'N', 'Ξ' => 'X', 'Ο' => 'O', 'Π' => 'P',
      'Ρ' => 'R', 'Σ' => 'S', 'Τ' => 'T', 'Υ' => 'Y', 'Φ' => 'F', 'Χ' => 'CH', 'Ψ' => 'PS', 'Ω' => 'O'
    }.freeze

    BULGARIAN = {
      'А' => 'A', 'Б' => 'B', 'В' => 'V', 'Г' => 'G', 'Д' => 'D', 'Е' => 'E', 'Ж' => 'ZH', 'З' => 'Z',
      'И' => 'I', 'Й' => 'Y', 'К' => 'K', 'Л' => 'L', 'М' => 'M', 'Н' => 'N', 'О' => 'O', 'П' => 'P',
      'Р' => 'R', 'С' => 'S', 'Т' => 'T', 'У' => 'U', 'Ф' => 'F', 'Х' => 'H', 'Ц' => 'TS', 'Ч' => 'CH',
      'Ш' => 'SH', 'Щ' => 'SHT', 'Ъ' => 'A', 'Ь' => 'Y', 'Ю' => 'YU', 'Я' => 'YA'
    }.freeze

    PUNCTUATION = {
      '[' => '(', '{' => '(', ']' => ')', '}' => ')', '\\' => '/', '|' => '/', '~' => '-', '_' => '-',
      '`' => "'", ';' => ',', '¿' => '?', '€' => 'E', '@' => '(at)', '&' => '+',
      '’' => "'", '‘' => "'", '‚' => "'", '‹' => "'", '›' => "'", "\u02BC" => "'",
      "\u2010" => '-', "\u2011" => '-', '–' => '-', '—' => '-', "\u2212" => '-',
      '«' => '', '»' => '', '“' => '', '”' => '', '„' => ''
    }.freeze

    UPPERCASE = { **LATIN, **GREEK, **BULGARIAN }.freeze
    LIGATURES = ('ﬀ'..'ﬆ').to_h { |ligature| [ligature, ligature.unicode_normalize(:nfkd)] }.freeze

    REPLACEMENTS = {
      **UPPERCASE, **UPPERCASE.to_h { |letter, latin| [letter.downcase, latin.downcase] },
      'ς' => 's', 'ı' => 'i', **LIGATURES, **PUNCTUATION
    }.freeze

    ISO_BODY = "\u0000-\uFFFC\u{10000}-\u{10FFFF}"
    IDENTIFIER_BODY = "A-Za-z0-9+?/:().,' -"
    EPC_BODY = "A-Za-z0-9/?:().,'+ -"
    DK_BODY = "ÄäÖöÜüß&*$%#{EPC_BODY}".freeze
    AT_BODY = %q{A-Za-z0-9+/?:().,'äöüßÄÖÜ&><"|€$§%!=#~;*{}\[\]@\\\\_°\^ -}
    SPS_BODY = "\u0020-\u007E\u00A0-\u00AC\u00AE-\u017F\u0218-\u021B\u20AC"

    class Alphabet
      def initialize(body)
        @accepted = /\A[#{body}]*\z/
        @rejected = /[^#{body}]/
        @replacements = Hash.new { |memo, char| memo[char] = replacement(char) }
        freeze
      end

      def fit(value)
        return value if value.match?(@accepted)

        value = value.unicode_normalize(:nfc) unless value.ascii_only?
        fitted = value.gsub(@rejected, @replacements).strip.freeze
        unreadable?(value, fitted) ? '' : fitted
      end

      private

      # Dots only, in place of a name or a reference: left empty, for the validation to refuse.
      def unreadable?(value, fitted) = !fitted.match?(ALPHANUMERIC) && value.match?(ALPHANUMERIC_OR_INVALID)

      def replacement(char)
        return ' ' if char.match?(/\p{Z}/)
        return REPLACEMENTS[char] if REPLACEMENTS.key?(char)

        base = char.unicode_normalize(:nfd).gsub(INVISIBLES, '')
        base.match?(@accepted) ? base : REPLACEMENTS.fetch(base, '.')
      end
    end
    private_constant :Alphabet

    attr_reader :id

    # Always frozen: an attribute can be shared by several copies of a model.
    def self.sanitize(value)
      return if value.nil?

      text = utf8(value)
      text = text.gsub(CONTROL_SPACES, ' ').gsub(CONTROLS, '') if text.match?(CONTROLS)
      text.strip.freeze
    end

    def self.utf8(value)
      text = value.is_a?(BigDecimal) ? value.to_s('F') : value.to_s
      text = String.new(text, encoding: Encoding::UTF_8) if text.encoding == Encoding::BINARY
      return text if text.encoding == Encoding::UTF_8 && text.valid_encoding?

      text.encode('UTF-8', invalid: :replace, undef: :replace, replace: INVALID).scrub(INVALID)
    end

    def initialize(charset_id, text_body, identifier_body = IDENTIFIER_BODY)
      @id = charset_id
      @text = Alphabet.new(text_body)
      @identifier = Alphabet.new(identifier_body)
      freeze
    end

    def text(value)
      fit(@text, value)
    end

    def identifier(value)
      fit(@identifier, value)
    end

    ISO = new(:iso, ISO_BODY, ISO_BODY)
    EPC = new(:epc, EPC_BODY)
    DK = new(:dk, DK_BODY)
    AT = new(:at, AT_BODY)
    SPS = new(:sps, SPS_BODY)

    private

    def fit(alphabet, value)
      alphabet.fit(self.class.sanitize(value)) unless value.nil?
    end
  end
end
