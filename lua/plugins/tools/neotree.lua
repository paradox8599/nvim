-- Neo-tree with two local workarounds (kept minimal, revisit on upstream fixes):
--
-- 1. Monkey-patch `find_existing_worktree`: upstream's version excludes
--    `worktree_root == path` when matching and caches the failed lookup as
--    `false`, so when the tree root IS the repo root (single-repo configs),
--    the first early query poisons the cache and `]g`/`[g` (next/prev
--    git modified) silently no-op forever. Patch: check `M.worktrees[path]`
--    directly and never write `false` into the cache.
--
-- 2. Replace `next_git_modified`/`prev_git_modified`: upstream skips
--    untracked (`?`) and ignored (`!`) files; we include untracked files
--    (ignored files stay excluded).

---@type LazySpec
return {
  "nvim-neo-tree/neo-tree.nvim",
  init = function()
    -- No "init-done" User event exists in neo-tree, so patch lazily: hook
    -- require of the commands module that owns next/prev_git_modified.
    -- The commands module requires neo-tree.git and neo-tree.utils itself,
    -- so by the time it loads, require("neo-tree") config is set up enough
    -- for both modules to be patched in their final form.
    local patched = false
    local function patch()
      if patched then return end
      patched = true
      local ok_git, git = pcall(require, "neo-tree.git")
      local ok_utils, utils = pcall(require, "neo-tree.utils")
      if not (ok_git and ok_utils) then
        patched = false
        return
      end

        git.find_existing_worktree = function(path)
          local worktree = git.worktrees[path]
          if worktree then return path, worktree end
          local longest_worktree_root, deepest_worktree
          for worktree_root, wt in pairs(git.worktrees) do
            if utils.is_subpath(worktree_root, path, true) then
              if not longest_worktree_root or #worktree_root > #longest_worktree_root then
                longest_worktree_root, deepest_worktree = worktree_root, wt
              end
            end
          end
          git._upward_worktree_cache[path] = longest_worktree_root or false
          return longest_worktree_root, deepest_worktree
        end

        local fs_commands = require "neo-tree.sources.filesystem.commands"
        local renderer = require "neo-tree.ui.renderer"
        local uv = vim.uv or vim.loop

        local focus_next_git_modified = function(state, reverse, include_untracked)
          local node = assert(state.tree:get_node())
          local current_path = node:get_id()
          local _, worktree_info = git.find_existing_worktree(current_path)
          if not utils.truthy(worktree_info) then return end
          local skip_status = include_untracked and { "!" } or { "!", "?" }
          local paths = { current_path }
          for path, status in pairs(worktree_info.status) do
            if path ~= current_path and not vim.tbl_contains(skip_status, status) then
              if utils.is_subpath(state.path, path) then table.insert(paths, path) end
            end
          end
          local sorted_paths = utils.sort_by_tree_display(paths)
          local is_file = function(path)
            local success, stats = pcall(uv.fs_stat, path)
            return (success and stats and stats.type ~= "directory" or false)
          end
          local passed, target = false, nil
          local from, to, increment = 1, #sorted_paths, 1
          if reverse then from, to, increment = #sorted_paths, 1, -1 end
          for i = from, to, increment do
            local path = sorted_paths[i]
            if target == nil and is_file(path) then target = path end
            if passed then
              if is_file(path) then
                target = path
                break
              end
            elseif path == current_path then
              passed = true
            end
          end
          if state.tree:get_node(target) then
            renderer.focus_node(state, target)
          else
            require("neo-tree.sources.filesystem").navigate(state, state.path, target, nil, false)
          end
        end

        fs_commands.next_git_modified = function(state) focus_next_git_modified(state, false, true) end
        fs_commands.prev_git_modified = function(state) focus_next_git_modified(state, true, true) end
    end

    -- Patch on first load of the filesystem commands module (lazy-loaded
    -- together with the rest of neo-tree).
    local orig_require = _G.require
    ---@diagnostic disable-next-line: luau-lsp-undefined-global
    _G.require = function(name, ...)
      local mod = orig_require(name, ...)
      if name == "neo-tree.sources.filesystem.commands" then patch() end
      return mod
    end
  end,
  opts = {
    enable_git_status = true,
    filesystem = {
      hijack_netrw_behavior = "open_current",
      filtered_items = {
        hide_dotfiles = true,
        hide_by_name = {},
        hide_by_pattern = {},
        always_show = {
          ".env",
          ".env.production",
          ".env.development",
          ".env.prod",
          ".env.dev",
          ".env.staging",
          ".env.preview",
          ".env.local",
          ".env.example",
          ".env.test",
        },
        never_show = {},
        never_show_by_pattern = {},
      },
    },
  },
}
