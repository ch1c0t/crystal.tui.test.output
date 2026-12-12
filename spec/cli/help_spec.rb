require_relative 'helper'

describe 'cli' do
  it 'describes the crystal.tui output application and fixture runner' do
    stdout, = cli '--help'
    expect(stdout).to include 'crystal.tui'
    expect(stdout).to include 'tmux.repl.output-style view'
    expect(stdout).to include '--fixture DIRECTORY'
  end
end
