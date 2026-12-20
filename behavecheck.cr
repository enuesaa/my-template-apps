require "option_parser"

record Check, directory : String, command : String, script : String
record Result, check : Check, passed : Bool, log : String

LOG_TAIL_LINES     = 30
COMPOSE_FILE_NAMES = ["compose.yml", "compose.yaml"]

def pnpm_check(directory : String) : Check
  install_and_build = "mkdir /app" \
                      " && tar -C /src --exclude=node_modules --exclude=dist -cf - . | tar -C /app -xf -" \
                      " && cd /app && npm install -g pnpm && pnpm install --frozen-lockfile && pnpm build"
  source = File.expand_path(directory)
  Check.new(directory, "pnpm build", "docker run --rm -v #{source}:/src:ro node:lts sh -c '#{install_and_build}'")
end

def uv_check(directory : String) : Check
  install_and_run = "mkdir /app" \
                    " && tar -C /src --exclude=.venv -cf - . | tar -C /app -xf -" \
                    " && cd /app && pip install uv && uv sync --frozen && uv run python main.py"
  source = File.expand_path(directory)
  Check.new(directory, "uv sync", "docker run --rm -v #{source}:/src:ro python:3 sh -c '#{install_and_run}'")
end

def compose_check(directory : String) : Check
  project = "behavecheck-#{directory}"
  script = "docker compose -p #{project} up --build --wait; code=$?;" \
           " docker compose -p #{project} down -v; exit $code"
  Check.new(directory, "docker compose up", script)
end

def checks_for(directory : String) : Array(Check)
  checks = [] of Check
  checks << pnpm_check(directory) if File.exists?(File.join(directory, "pnpm-lock.yaml"))
  checks << uv_check(directory) if File.exists?(File.join(directory, "uv.lock"))
  checks << compose_check(directory) if COMPOSE_FILE_NAMES.any? { |name| File.exists?(File.join(directory, name)) }
  checks
end

def candidate_directories : Array(String)
  Dir.children(".").select { |name| File.directory?(name) && !name.starts_with?(".") && name != "node_modules" }
end

def changed_directories(base : String) : Array(String)
  diff = `git diff --name-only #{base}...HEAD`
  diff.lines.map { |path| path.split("/").first }.uniq.select { |name| File.directory?(name) }
end

GREEN = "\e[32m"
RED   = "\e[31m"
CYAN  = "\e[36m"
RESET = "\e[0m"

def execute(check : Check) : Result
  prefix = "#{CYAN}#{check.directory} |#{RESET} "
  STDERR.puts "#{prefix}RUN #{check.command}"
  log = IO::Memory.new
  process = Process.new("{ #{check.script}; } 2>&1", shell: true, chdir: check.directory, output: Process::Redirect::Pipe)
  process.output.each_line do |line|
    log.puts line
    STDERR.puts "#{prefix}#{line}"
  end
  passed = process.wait.success?
  color = passed ? GREEN : RED
  STDERR.puts "#{prefix}#{color}#{passed ? "PASS" : "FAIL"}#{RESET} #{check.command}"
  Result.new(check, passed, log.to_s)
end

def print_report(results : Array(Result))
  puts "# Behavecheck"
  puts
  puts "| dir | command | result |"
  puts "|---|---|---|"
  results.each do |result|
    puts "| #{result.check.directory} | #{result.check.command} | #{result.passed ? "✅" : "❌"} |"
  end

  results.reject(&.passed).each do |result|
    puts
    puts "<details><summary>#{result.check.directory} / #{result.check.command}</summary>"
    puts
    puts "```"
    puts result.log.lines.last(LOG_TAIL_LINES).join("\n")
    puts "```"
    puts "</details>"
  end
end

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
