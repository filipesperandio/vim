local t = require('harness')
local project = require('agent_workflow.project')
local fake_runner = require('fake_runner')

local home, real_home

local function mkdir(path)
  vim.fn.mkdir(path, 'p')
  return path
end

local function write(path, lines)
  mkdir(vim.fs.dirname(path))
  vim.fn.writefile(lines, path)
  return path
end

t.describe('project', function()
  t.before_each(function()
    real_home = real_home or vim.env.HOME
    home = t.tmpdir()
    vim.env.HOME = home
  end)

  t.describe('find_root', function()
    t.it('uses the repo-level projects folder', function()
      local root = mkdir(home .. '/tremendous/projects')
      local start = mkdir(home .. '/tremendous/monorepo/app')
      t.eq({ project.find_root(start, home) }, { root, true })
    end)

    t.it('checks the start directory first', function()
      local own = mkdir(home .. '/work/repo/projects')
      mkdir(home .. '/work/projects')
      t.eq({ project.find_root(home .. '/work/repo', home) }, { own, true })
    end)

    t.it('checks home itself', function()
      local root = mkdir(home .. '/projects')
      t.eq({ project.find_root(mkdir(home .. '/workspaces/ideas/new-idea'), home) }, { root, true })
    end)

    t.it('falls back to home/projects when none is found', function()
      t.eq({ project.find_root(mkdir(home .. '/workspaces/ideas'), home) }, { home .. '/projects', false })
    end)

    t.it('does not look above home', function()
      local outer = t.tmpdir()
      mkdir(outer .. '/projects')
      local inner_home = mkdir(outer .. '/me')
      t.eq({ project.find_root(mkdir(inner_home .. '/code'), inner_home) }, { inner_home .. '/projects', false })
    end)

    t.it('walks up to / when started outside home', function()
      local outside = t.tmpdir()
      local root = mkdir(outside .. '/projects')
      t.eq({ project.find_root(mkdir(outside .. '/a/b'), home) }, { root, true })
    end)
  end)

  t.describe('git helpers', function()
    t.it('reads the repo top level and branch', function()
      local fake = fake_runner.new({
        { { 'git', '-C', '/code/app', 'rev-parse' }, { stdout = '/code\n' } },
        { { 'git', '-C', '/code/app', 'branch' }, { stdout = 'main\n' } },
      })
      t.eq(project.repo_of('/code/app', fake), '/code')
      t.eq(project.branch_of('/code/app', fake), 'main')
      t.eq(fake.calls[1].cmd, { 'git', '-C', '/code/app', 'rev-parse', '--show-toplevel' })
      t.eq(fake.calls[2].cmd, { 'git', '-C', '/code/app', 'branch', '--show-current' })
    end)

    t.it('returns nil outside a repo or on a detached head', function()
      local fake = fake_runner.new({
        { { 'git', '-C', '/x', 'rev-parse' }, { code = 128, stderr = 'not a git repository' } },
      })
      t.eq(project.repo_of('/x', fake), nil)
      t.eq(project.branch_of('/x', fake), nil)
    end)

    t.it('creates the root and runs git init outside a repo', function()
      local path = home .. '/projects'
      local fake = fake_runner.new({ { { 'git', '-C', path, 'rev-parse' }, { code = 128 } } })
      project.create_root(path, fake)
      t.eq(vim.fn.isdirectory(path), 1)
      t.eq(fake.calls[2].cmd, { 'git', 'init', path })
    end)

    t.it('skips git init inside a repo', function()
      local path = home .. '/repo/projects'
      local fake = fake_runner.new({ { { 'git', '-C', path, 'rev-parse' }, { stdout = home .. '/repo\n' } } })
      project.create_root(path, fake)
      t.eq(#fake.calls, 1)
    end)

    t.it('initializes a real repository', function()
      local path = home .. '/projects'
      project.create_root(path, require('agent_workflow.runner').default)
      t.eq(vim.fn.isdirectory(path .. '/.git'), 1)
    end)
  end)

  t.describe('index', function()
    t.it('renders repo with ~ and the branches', function()
      t.eq(project.render_index({ repo = home .. '/tremendous/monorepo', branches = { 'main' } }, 'agent-workflow'), {
        '---',
        'repo: ~/tremendous/monorepo',
        'branches:',
        '  - main',
        '---',
        '# agent-workflow',
      })
    end)

    t.it('omits repo when absent', function()
      t.eq(project.render_index({ branches = {} }, 'x'), { '---', 'branches: []', '---', '# x' })
    end)

    t.it('reads what it renders, expanding ~', function()
      local dir = mkdir(home .. '/projects/p')
      vim.fn.writefile(project.render_index({ repo = home .. '/code', branches = { 'main', 'feature' } }, 'p'), dir .. '/_index.md')
      t.eq(project.read_index(dir), { repo = home .. '/code', branches = { 'main', 'feature' } })
    end)

    t.it('reads inline branch lists and quoted values', function()
      local dir = home .. '/projects/q'
      write(dir .. '/_index.md', { '---', 'repo: "/srv/app"', "branches: [main, 'dev']", 'title: Q', '---' })
      t.eq(project.read_index(dir), { repo = '/srv/app', branches = { 'main', 'dev' } })
    end)

    t.it('uses the enclosing repo when repo is omitted', function()
      local repo = mkdir(home .. '/tremendous/monorepo')
      mkdir(repo .. '/.git')
      local dir = repo .. '/projects/p'
      write(dir .. '/_index.md', { '---', 'branches:', '  - main', '---' })
      t.eq(project.read_index(dir), { repo = repo, branches = { 'main' } })
    end)

    t.it('reads a missing index as empty', function()
      t.eq(project.read_index(mkdir(home .. '/projects/none')), { repo = nil, branches = {} })
    end)
  end)

  t.describe('scaffold', function()
    t.it('writes the index and the proposal', function()
      local root = mkdir(home .. '/projects')
      local result = project.scaffold(root, 'retry', { repo = home .. '/code', branch = 'main' })
      t.eq(result, {
        root = root,
        dir = root .. '/retry',
        name = 'retry',
        index = { repo = home .. '/code', branches = { 'main' } },
        entry = root .. '/retry/changes/retry/proposal.md',
      })
      t.eq(vim.fn.readfile(root .. '/retry/_index.md'), { '---', 'repo: ~/code', 'branches:', '  - main', '---', '# retry' })
      t.eq(vim.fn.readfile(root .. '/retry/changes/retry/proposal.md'), {
        '# Proposal: retry', '', '## Why', '', '## What changes', '', '## Out of scope',
      })
    end)

    t.it('opens the proposal of a new project', function()
      local root = mkdir(home .. '/projects')
      t.eq(project.scaffold(root, 'fresh', {}).entry, root .. '/fresh/changes/fresh/proposal.md')
    end)

    t.it('reuses an existing folder, adding only the index', function()
      local root = mkdir(home .. '/projects')
      write(root .. '/loose/todo.md', { '- an idea' })
      local result = project.scaffold(root, 'loose', { repo = home .. '/code', branch = 'main' })
      t.eq(result.entry, root .. '/loose/_index.md')
      t.eq(vim.fn.readfile(root .. '/loose/_index.md'), { '---', 'repo: ~/code', 'branches:', '  - main', '---', '# loose' })
      t.eq(vim.fn.readfile(root .. '/loose/todo.md'), { '- an idea' })
      t.falsy(vim.uv.fs_stat(root .. '/loose/changes'), 'no change folder')
    end)

    t.it('keeps an existing index untouched', function()
      local root = mkdir(home .. '/projects')
      write(root .. '/kept/_index.md', { '---', 'repo: ~/old', '---', '# kept' })
      local result = project.scaffold(root, 'kept', { repo = home .. '/new', branch = 'main' })
      t.eq(result.entry, root .. '/kept/_index.md')
      t.eq(vim.fn.readfile(root .. '/kept/_index.md'), { '---', 'repo: ~/old', '---', '# kept' })
    end)
  end)

  t.describe('find and changes', function()
    t.it('finds the project holding a file', function()
      local root = mkdir(home .. '/projects')
      project.scaffold(root, 'p', {})
      local found = project.find(root .. '/p/changes/p/proposal.md')
      t.eq(found.dir, root .. '/p')
      t.eq(found.name, 'p')
      t.eq(found.root, root)
      t.eq(project.find(root .. '/p').dir, root .. '/p')
    end)

    t.it('finds nothing outside a project', function()
      t.eq(project.find(mkdir(home .. '/elsewhere')), nil)
    end)

    t.it('lists change folders sorted by name', function()
      local root = mkdir(home .. '/projects')
      local p = project.scaffold(root, 'p', {})
      mkdir(p.dir .. '/changes/alpha')
      write(p.dir .. '/changes/notes.md', {})
      t.eq(project.changes(p), {
        { name = 'alpha', dir = p.dir .. '/changes/alpha', tasks_path = p.dir .. '/changes/alpha/tasks.md' },
        { name = 'p', dir = p.dir .. '/changes/p', tasks_path = p.dir .. '/changes/p/tasks.md' },
      })
    end)

    t.it('lists no changes when the folder is missing', function()
      t.eq(project.changes({ dir = mkdir(home .. '/bare') }), {})
    end)
  end)

  t.describe('recent', function()
    local function touch(path, seconds)
      write(path, {})
      vim.uv.fs_utime(path, seconds, seconds)
    end

    t.it('lists projects by their newest file, newest first, up to the limit', function()
      local root = mkdir(home .. '/projects')
      touch(root .. '/old/_index.md', 100)
      touch(root .. '/busy/_index.md', 100)
      touch(root .. '/busy/changes/busy/tasks.md', 900)
      touch(root .. '/mid/_index.md', 500)
      touch(root .. '/stale/_index.md', 50)
      mkdir(root .. '/loose')
      t.eq(project.recent(root, 3), { 'busy', 'mid', 'old' })
    end)

    t.it('lists nothing when the root is missing', function()
      t.eq(project.recent(home .. '/none', 5), {})
    end)
  end)
end)
