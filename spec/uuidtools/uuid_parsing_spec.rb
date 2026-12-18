require File.expand_path("../../spec_helper.rb", __FILE__)

describe UUIDTools::UUID, "when parsing" do
  it "should decode every field without modifying the input" do
    string = "01234567-89aB-cDeF-0123-456789aBcDeF".freeze
    uuid = UUIDTools::UUID.parse(string)
    expect([uuid.time_low, uuid.time_mid, uuid.time_hi_and_version,
      uuid.clock_seq_hi_and_reserved, uuid.clock_seq_low, uuid.nodes]).to eql(
      [0x01234567, 0x89ab, 0xcdef, 0x01, 0x23, [0x45, 0x67, 0x89, 0xab, 0xcd, 0xef]]
    )
    expect(string).to eql("01234567-89aB-cDeF-0123-456789aBcDeF")
    expect(UUIDTools::UUID.parse("00000000-0000-0000-0000-000000000000")).to be_nil_uuid
    expect(UUIDTools::UUID.parse("FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF").to_i).
      to eql((1 << 128) - 1)
  end

  it "should reject malformed strings before decoding hexadecimal" do
    string = "01234567-89ab-cdef-0123-456789abcdef"
    string.length.times do |index|
      invalid = string.dup
      invalid[index] = (string[index] == "-" ? "0" : "g")
      expect { UUIDTools::UUID.parse(invalid) }.
        to raise_error(ArgumentError, "Invalid UUID format.")
    end
    ["", string[0, 35], string.delete("-"), " #{string}", "#{string}\n",
      "#{string}\0", string.sub("a", "\uFF21")].each do |invalid|
      expect { UUIDTools::UUID.parse(invalid) }.
        to raise_error(ArgumentError, "Invalid UUID format.")
    end
    expect { UUIDTools::UUID.parse(nil) }.to raise_error(TypeError)
  end

  it "should decode every hexadecimal digit in each field in either case" do
    16.times do |digit|
      hex = digit.to_s(16)
      string = [hex * 8, hex * 4, hex * 4, hex * 4, hex * 12].join("-")
      expected = UUIDTools::UUID.new(digit * 0x11111111, digit * 0x1111,
        digit * 0x1111, digit * 0x11, digit * 0x11, [digit * 0x11] * 6)
      expect(UUIDTools::UUID.parse(string)).to eql(expected)
      expect(UUIDTools::UUID.parse(string.upcase)).to eql(expected)
      expect(UUIDTools::UUID.parse(string.force_encoding(Encoding::ASCII_8BIT))).
        to eql(expected)
    end
  end

  it "should preserve subclass initialization when parsing" do
    subclass = Class.new(UUIDTools::UUID) do
      attr_reader :initialized
      def initialize(*args)
        super
        @initialized = true
      end
    end
    uuid = subclass.parse("01234567-89ab-cdef-0123-456789abcdef")
    expect(uuid).to be_kind_of(subclass)
    expect(uuid.initialized).to eql(true)
  end

  it "should validate with the Ruby 2.3 regexp fallback" do
    # Ruby 2.3 regexps lack match?; an object offering only =~ stands in for one.
    pattern = UUIDTools::UUID.const_get(:PARSE_REGEXP)
    legacy = Object.new
    legacy.define_singleton_method(:=~) { |string| pattern =~ string }
    stub_const("UUIDTools::UUID::PARSE_REGEXP", legacy)
    expect(UUIDTools::UUID.parse("01234567-89AB-CDEF-0123-456789ABCDEF").to_s).
      to eql("01234567-89ab-cdef-0123-456789abcdef")
    expect { UUIDTools::UUID.parse("01234567-89ab-cdef-0123-456789abcdeg") }.
      to raise_error(ArgumentError, "Invalid UUID format.")
  end

  it "should correctly parse the MAC address from a timestamp version UUID" do
    expect(UUIDTools::UUID.timestamp_create.mac_address).to eql(
      UUIDTools::UUID.mac_address
    )
  end

  it "should correctly parse the variant from a timestamp version UUID" do
    expect(UUIDTools::UUID.timestamp_create.variant).to eql(0b100)
  end

  it "should correctly parse the version from a timestamp version UUID" do
    expect(UUIDTools::UUID.timestamp_create.version).to eql(1)
  end

  it "should correctly parse the timestamp from a timestamp version UUID" do
    expect(UUIDTools::UUID.timestamp_create.timestamp).to be < (Time.now + 1)
    expect(UUIDTools::UUID.timestamp_create.timestamp).to be > (Time.now - 1)
  end

  it "should not treat a timestamp version UUID as a nil UUID" do
    expect(UUIDTools::UUID.timestamp_create).not_to be_nil_uuid
  end

  it "should not treat a timestamp version UUID as a random node UUID" do
    allow(UUIDTools::UUID).to receive(:mac_address) { "aa:bb:cc:dd:ee:ff" }
    expect(UUIDTools::UUID.timestamp_create).not_to be_random_node_id
  end

  it "should treat a timestamp version UUID as a random node UUID " +
      "if there is no MAC address" do
    old_mac_address = UUIDTools::UUID.mac_address
    UUIDTools::UUID.mac_address = nil
    expect(UUIDTools::UUID.timestamp_create).to be_random_node_id
    UUIDTools::UUID.mac_address = old_mac_address
  end

  it "should correctly identify the nil UUID" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).to be_nil_uuid
  end

  it "should correctly identify timestamp version UUIDs as valid" do
    expect(UUIDTools::UUID.timestamp_create).to be_valid
  end

  it "should correctly identify random number version UUIDs as valid" do
    expect(UUIDTools::UUID.random_create).to be_valid
  end

  it "should correctly identify SHA1 hash version UUIDs as valid" do
    expect(UUIDTools::UUID.sha1_create(
      UUIDTools::UUID_URL_NAMESPACE, 'http://sporkmonger.com'
    )).to be_valid
  end

  it "should correctly identify MD5 hash version UUIDs as valid" do
    expect(UUIDTools::UUID.md5_create(
      UUIDTools::UUID_URL_NAMESPACE, 'http://sporkmonger.com'
    )).to be_valid
  end

  it "should not identify the nil UUID as valid" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).not_to be_valid
  end

  it "should not identify UUIDs prefixed by other strings as valid" do
    expect do
      UUIDTools::UUID.parse("bogus\n#{UUIDTools::UUID.random_create}")
    end.to raise_error(ArgumentError)
  end

  it "should not identify UUIDs suffixed by other strings as valid" do
    expect do
      UUIDTools::UUID.parse("#{UUIDTools::UUID.random_create}\nbogus")
    end.to raise_error(ArgumentError)
  end

  it "should parse v7 UUIDs as valid" do
    expect(UUIDTools::UUID.parse("01957ca6-fc1a-7322-956e-e9e6c53cab55")).to be_valid
  end

  it "should allow for sorting of UUID arrays" do
    uuids = []
    1000.times do
      uuids << UUIDTools::UUID.timestamp_create
    end
    uuids.sort!
    expect(uuids.first).to be < uuids.last
    expect(uuids.last).to be > uuids.first
  end

  it "should allow for comparison of UUIDs" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).to be <
      UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 1])
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 1])).to be >
      UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).to eql(
      UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0]))
  end

  it "should produce the correct hexdigest for a UUID" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0]).hexdigest).to eql(
      '00000000000000000000000000000000')
    expect(UUIDTools::UUID.new(1, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0]).hexdigest).to eql(
      '00000001000000000000000000000000')
    expect(UUIDTools::UUID.timestamp_create.hexdigest.size).to eql(32)
  end

  it "should produce a sane hash value for a UUID" do
    uuid = UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])
    expect(uuid.to_i).to eql(0)
    expect(uuid.hash).to be_kind_of(Integer)
  end

  it "should produce the correct URI for a UUID" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0]).to_uri).to eql(
      'urn:uuid:00000000-0000-0000-0000-000000000000')
  end

  it "should correctly test UUID equality" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).to eql(
      UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])
    )
  end

  it "should correctly parse integers" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).to eql(
      UUIDTools::UUID.parse_int(0))
    expect(UUIDTools::UUID.parse_int(0)).to be_nil_uuid
    uuid = UUIDTools::UUID.timestamp_create
    expect(UUIDTools::UUID.parse_int(uuid.to_i)).to eql(uuid)
  end

  it "should correctly parse hexdigests" do
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).to eql(
      UUIDTools::UUID.parse_hexdigest('00000000000000000000000000000000'))
    expect(UUIDTools::UUID.parse_hexdigest(
      '00000000000000000000000000000000'
    )).to be_nil_uuid
    uuid = UUIDTools::UUID.timestamp_create
    expect(UUIDTools::UUID.parse_hexdigest(uuid.hexdigest)).to eql(uuid)
  end

  it "should correctly parse raw bytes" do
    # NOTE: Short Input
    expect(UUIDTools::UUID.new(0, 0, 0, 0, 0, [0, 0, 0, 0, 0, 0])).to eql(
      UUIDTools::UUID.parse_raw(+"")
    )

    # NOTE: Nil Input
    expect(
      UUIDTools::UUID.parse_raw(+"\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0")
    ).to be_nil_uuid

    # NOTE: Realistic Input
    uuid = UUIDTools::UUID.timestamp_create
    expect(UUIDTools::UUID.parse_raw(uuid.raw)).to eql(uuid)

    # NOTE: Long input
    raw192bit = "\1\2\3\4\5\6\7\8" + uuid.raw
    expect(UUIDTools::UUID.parse_raw(raw192bit)).to eql(uuid)
  end
end
