require_relative 'helper'

describe 'cli' do
  it 'prints output-pane acceptance help' do
    stdout, = cli '--help'
    expect(stdout.first).to include 'tmux.repl.output'
    expect(stdout.first).to include 'end-to-end scenarios'
  end
end
