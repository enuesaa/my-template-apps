require "option_parser"
require "./createlib"
require "./createprompt"

VERSION = {{ env("VERSION") || "unknown" }}

OptionParser.parse do |p|
  p.banner = "create"

  p.on("--version", "Show version") do
    puts "create #{VERSION}"
    exit
  end

  p.on("--help", "Show help message") do
    puts p
    exit
  end

  p.invalid_option do |flag|
    abort "create: unknown option #{flag}\n\n#{p}"
  end
end

names = extract_template_names()
abort "create: no templates found" if names.empty?

name = ARGV.shift? || select_prompt(names)
dest = ARGV.shift? || input_prompt("output", "./")
expand(name, dest)
