require_relative 'helper'

describe 'cli' do
  it 'prints output-pane acceptance help' do
    stdout, = cli '--help'
    expect(stdout.lines.first).to include 'tmux.repl.output'
    expect(stdout.lines.first).to include 'end-to-end scenarios'
  end
end
