record Check, directory : String, kind : String, script : String
record Result, check : Check, passed : Bool, log : String

LOG_TAIL_LINES = 30
COMPOSE_FILE_NAMES = ["compose.yml", "compose.yaml", "docker-compose.yml"]

def pnpm_check(directory : String) : Check
  install_and_build = "mkdir /app" \
                      " && tar -C /src --exclude=node_modules --exclude=dist -cf - . | tar -C /app -xf -" \
                      " && cd /app && npm install -g pnpm && pnpm install --frozen-lockfile && pnpm build"
  source = File.expand_path(directory)
  Check.new(directory, "pnpm", "docker run --rm -v #{source}:/src:ro node:lts sh -c '#{install_and_build}'")
end

def compose_check(directory : String) : Check
  project = "verify-#{directory}"
  script = "docker compose -p #{project} up --build --wait; code=$?;" \
           " docker compose -p #{project} down -v; exit $code"
  Check.new(directory, "compose", script)
end

def checks_for(directory : String) : Array(Check)
  checks = [] of Check
  checks << pnpm_check(directory) if File.exists?(File.join(directory, "pnpm-lock.yaml"))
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

def execute(check : Check) : Result
  STDERR.puts "RUN  #{check.kind} #{check.directory}"
  log = IO::Memory.new
  tee = IO::MultiWriter.new(log, STDERR)
  passed = Process.run(check.script, shell: true, chdir: check.directory, output: tee, error: tee).success?
  STDERR.puts "#{passed ? "PASS" : "FAIL"} #{check.kind} #{check.directory}"
  Result.new(check, passed, log.to_s)
end

def print_report(results : Array(Result))
  puts "## verify"
  puts
  puts "| dir | check | result |"
  puts "|---|---|---|"
  results.each do |result|
    puts "| #{result.check.directory} | #{result.check.kind} | #{result.passed ? "✅" : "❌"} |"
  end

  results.reject(&.passed).each do |result|
    puts
    puts "<details><summary>#{result.check.directory} / #{result.check.kind}</summary>"
    puts
    puts "```"
    puts result.log.lines.last(LOG_TAIL_LINES).join("\n")
    puts "```"
    puts "</details>"
  end
end

base = ARGV.first?
directories = base ? changed_directories(base) : candidate_directories
results = directories.sort.flat_map { |directory| checks_for(directory) }.map { |check| execute(check) }

print_report(results)
exit(results.all?(&.passed) ? 0 : 1)
