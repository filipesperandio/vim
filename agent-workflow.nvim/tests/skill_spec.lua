local t = require('harness')
local skill = require('agent_workflow.skill')

t.describe('skill', function()
  t.it('finds the skill folder inside the plugin', function()
    t.truthy(vim.uv.fs_stat(skill.path('SKILL.md')), skill.path('SKILL.md'))
  end)

  t.it('uses an absolute path', function()
    t.truthy(vim.startswith(skill.path('SKILL.md'), '/'), skill.path('SKILL.md'))
  end)

  t.it('points at every reference the prompts use', function()
    for _, name in ipairs({ 'tasks', 'notes', 'tour', 'pair', 'factory' }) do
      t.truthy(vim.uv.fs_stat(skill.reference(name)), skill.reference(name))
    end
  end)

  t.it('fills template placeholders', function()
    t.eq(skill.template('proposal', { name = 'retry' })[1], '# Proposal: retry')
  end)

  t.it('rejects an unknown template', function()
    t.falsy(pcall(skill.template, 'nope', {}))
  end)
end)
