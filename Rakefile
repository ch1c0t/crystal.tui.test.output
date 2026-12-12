task :bgem do
  sh 'bundle exec bgem'

  # The TUI shard stores authoritative sources under src.source/. Generate
  # its Crystal entry point in the installed dependency before compiling.
  Dir.chdir("lib/tui") do
    sh "bundle exec bgem"
  end
end

task :build do
  sh 'shards build'
end

task :crystal_spec do
  sh 'crystal spec'
end

task :ruby_spec do
  sh 'bundle exec rspec'
end

task :spec => [:bgem, :build, :crystal_spec, :ruby_spec]

task :acceptance do
  sh 'bin/crystal.tui.test.output --fixture test/fixtures'
end

task :default => [:bgem, :build]
