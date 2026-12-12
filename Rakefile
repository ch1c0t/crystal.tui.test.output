task :bgem do
  sh 'bundle exec bgem'
end

task :build do
  sh 'shards build'
end

task :spec do
  sh 'bundle exec rspec'
end

task :acceptance do
  sh 'bin/crystal.tui.test.output'
end

task :default => [:bgem, :build]
