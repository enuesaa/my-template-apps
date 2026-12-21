require "option_parser"
require "./behavechecklib"

VERSION = {{ env("VERSION") || "unknown" }}
base = nil.as(String?)

OptionParser.parse do |p|
  p.banner = "Usage: behavecheck [options]"

  p.on("--base=BRANCH", "Verify only directories changed against BRANCH (e.g. origin/main)") do |branch|
    base = branch
  end

  p.on("--help", "Show help message") do
    puts p
    exit
  end

  p.on("--version", "Show version") do
    puts "behavecheck #{VERSION}"
    exit
  end

  p.invalid_option do |flag|
    abort "behavecheck: unknown option #{flag}\n\n#{p}"
  end
end

base_branch = base
directories = base_branch ? changed_directories(base_branch) : candidate_directories
results = directories.sort.flat_map { |directory| checks_for(directory) }.map { |check| execute(check) }

print_report(results)
exit(results.all?(&.passed) ? 0 : 1)
