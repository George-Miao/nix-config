-- Tern's next_layout changes the window chrome, not the panes in the tab.
local layouts = { "columns", "rows", "grid" }

local function currentTab(cx)
  local pane = cx.session:focused()
  local tab = pane and cx.session:tab_of(pane)
  return tab, tab and cx.session:layout(tab)
end

local function arrange(cx, step)
  local tab, layout = currentTab(cx)
  if not layout or not layout.root.split then return end

  -- Preserve the tree's reading order and leave floating panes out of the split.
  local blocks = {}
  local axes = {}
  local function visit(node)
    if node.pane then
      table.insert(blocks, node.pane)
    else
      axes[node.split] = true
      visit(node[1])
      visit(node[2])
    end
  end
  visit(layout.root)

  local current = if axes.right and axes.down then 3 elseif axes.down then 2 else 1
  local count = if #blocks == 2 then 2 else 3
  local function apply(cx, split)
    local _, err = cx.layout:arrange({ tabs = { { tab = tab, blocks = blocks, split = split } } })
    if err then cx:toast("error", "Cannot arrange panes", err) end
  end
  if step then
    apply(cx, layouts[(current - 1 + step) % count + 1])
  else
    local items = {}
    for i = 1, count do
      items[i] = { label = layouts[i], current = i == current }
    end
    cx:pick({ placeholder = "Pane layout", items = items }):next(function(item, _, cx)
      if item and cx then apply(cx, item.label) end
    end)
  end
end

tern.command({ id = "previous", title = "Previous pane layout", run = function(cx) arrange(cx, -1) end })
tern.command({ id = "next", title = "Next pane layout", run = function(cx) arrange(cx, 1) end })
tern.command({ id = "layouts", title = "Choose pane layout", run = arrange })
tern.command({
  id = "float",
  title = "Toggle floating terminals",
  run = function(cx)
    local _, layout = currentTab(cx)
    if not layout then return end
    if #layout.floats > 0 then
      cx:command("pip_stash_all")
    elseif layout.root.split then
      cx:command("pip")
    end
  end,
})
