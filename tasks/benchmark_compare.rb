#!/usr/bin/env ruby
# Compares UUIDTools performance between two checkouts and fails on regressions.
#
# Usage: ruby tasks/benchmark_compare.rb BASE_LIB_DIR HEAD_LIB_DIR [THRESHOLD_PERCENT]
#
# Each checkout is benchmarked in its own process; the best of several rounds
# is used to reduce noise from shared CI runners.
require 'benchmark'
require 'json'
require 'open3'

ROUNDS = 5

if ENV['UUIDTOOLS_BENCH_CHILD']
  $LOAD_PATH.unshift(ENV['UUIDTOOLS_BENCH_CHILD'])
  require 'uuidtools'

  uuid = UUIDTools::UUID
  namespace = UUIDTools::UUID_URL_NAMESPACE
  url = "http://www.ietf.org/rfc/rfc4122.txt"
  sample = uuid.random_create
  uuid_s = sample.to_s
  uuid_upper = uuid_s.upcase.freeze
  uuid_raw = sample.raw
  uuid_i = sample.to_i
  uuid_hex = sample.hexdigest
  other = uuid.random_create
  uuid.mac_address = "32:61:35:48:ee:2b"

  cases = {
    'Version 1' => proc { uuid.timestamp_create.to_s },
    'Version 3' => proc { uuid.md5_create(namespace, url).to_s },
    'Version 4' => proc { uuid.random_create.to_s },
    'Version 5' => proc { uuid.sha1_create(namespace, url).to_s },
    'parse' => proc { uuid.parse(uuid_s) },
    'parse (uppercase, frozen)' => proc { uuid.parse(uuid_upper) },
    'parse + to_s' => proc { uuid.parse(uuid_s).to_s },
    'parse_raw' => proc { uuid.parse_raw(uuid_raw) },
    'parse_int' => proc { uuid.parse_int(uuid_i) },
    'parse_hexdigest' => proc { uuid.parse_hexdigest(uuid_hex) },
    'convert_byte_string_to_int' => proc { uuid.convert_byte_string_to_int(uuid_raw) },
    'convert_int_to_byte_string' => proc { uuid.convert_int_to_byte_string(uuid_i, 16) },
    'to_s (uncached)' => proc { sample.send(:generate_s) },
    'to_i (uncached)' => proc { sample.send(:generate_i) },
    'raw (uncached)' => proc { sample.send(:generate_raw) },
    '<=>' => proc { sample <=> other },
    'valid?' => proc { sample.valid? }
  }

  n = 20_000
  results = {}
  cases.each do |name, block|
    # JIT-compiled runtimes (TruffleRuby, JRuby) need far more warm-up.
    (ENV.fetch('UUIDTOOLS_BENCH_WARMUP', '1').to_i * n).times(&block)
    best = ROUNDS.times.map { Benchmark.realtime { n.times(&block) } }.min
    results[name] = n / best
  end
  puts JSON.generate(results)
  exit 0
end

base_lib, head_lib, threshold = ARGV
abort "Usage: #{$0} BASE_LIB_DIR HEAD_LIB_DIR [THRESHOLD_PERCENT]" unless base_lib && head_lib
threshold = (threshold || 25).to_f

def run(lib)
  out, status = Open3.capture2(
    { 'UUIDTOOLS_BENCH_CHILD' => File.expand_path(lib) }, RbConfig.ruby, __FILE__
  )
  abort "Benchmark failed for #{lib}" unless status.success?
  JSON.parse(out.lines.last)
end

base = run(base_lib)
head = run(head_lib)

puts "Ruby: #{RUBY_DESCRIPTION}\n\n"
puts "| Benchmark | base (x/s) | head (x/s) | change |"
puts "|---|---:|---:|---:|"
regressions = []
base.each do |name, base_rate|
  head_rate = head.fetch(name)
  change = (head_rate / base_rate - 1) * 100
  regressions << name if change < -threshold
  puts "| #{name} | #{base_rate.round} | #{head_rate.round} | #{'%+.1f' % change}% |"
end

if regressions.empty?
  puts "\nNo regression beyond #{threshold}%."
else
  puts "\nRegression beyond #{threshold}%: #{regressions.join(', ')}"
  exit 1
end
