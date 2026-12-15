noctalia.setUpdateInterval(60000)
barWidget.setColor("primary")

local function show(result)
  local usage = result and result.exitCode == 0 and noctalia.json.decode(result.stdout)
  barWidget.setText(usage and usage.text or "Codex ?")
  barWidget.setTooltip(usage and usage.tooltip or "Codex usage is unavailable")
end

function update()
  if not noctalia.runAsync({ "codex-usage" }, show, 30000) then
    show(nil)
  end
end
