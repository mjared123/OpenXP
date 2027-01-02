local root = ...
local fake = dofile(root .. "/tests/lib/fakewow.lua")
local function start(save)
    local game = fake.New(root, {level=20, locale="deDE"}, save)
    local addon = game:LoadAddon()
    game:Login()
    addon.Settings.Show("arrow")
    return game, addon, addon.Settings.Page("arrow").sliders.arrowScale
end
local game, addon, slider = start()
assert(slider.value.text == "100%")
local function verify(expected, label)
    assert(math.abs(addon.settings.arrowScale - expected) < 1e-8)
    assert(slider.value.text == label)
    local view = addon.Arrow.view
    view:Set({mode="point", angle=0, distance="50 m", yards=50, label="Test"})
    assert(math.abs(view.frame:GetWidth() - 80 * expected) < 1e-8)
    assert(math.abs(view.frame.pointer:GetWidth() - view.style.size * expected) < 1e-8)
    local dock = assert(addon.Arrow.dockView)
    dock:Set({mode="point", angle=0, distance="50 m", yards=50, label="Test"})
    assert(math.abs(dock.frame:GetWidth() - math.min(60,40 * expected)) < 1e-8)
    assert(#game.errors == 0, table.concat(game.errors, " | "))
end
slider:SetValue(0)
verify(0.1, "10%")
slider:GetScript("OnMouseWheel")(slider, 1)
verify(0.15, "15%")
slider:SetValue(9)
verify(2, "200%")
slider:SetValue(0.1)
game, addon, slider = start(game:SavedVariables())
verify(0.1, "10%")
print("Arrow slider, pointer size, mouse wheel, upper limit and persisted 10% verified")
return 0
