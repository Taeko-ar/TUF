-- "Taeko" skin for Bagnon: the flat dark box and close button of the TUF windows.
-- Pick it in Bagnon's frame options (Skin). Bagnon's own color settings are ignored; the TUF theme and
-- background opacity apply instead (window "bagnon": its own opacity override in the settings).
-- Registered at login, once our saved options are loaded, only while the "bagnon.skin" option is on (changing it needs /reload).

local _, ns = ...
if not (Bagnon and Bagnon.Skins) then return end

ns.window("bagnon", { label = "Bagnon (Taeko skin)", blizzard = true })

local function register()
  Bagnon.Skins:Register {
    id = "Taeko", template = "BackdropTemplate", margin = 2,
    load = function(bg)
      ns.windowBg(bg, "bagnon")
      local frame = bg:GetParent()
      if not bg.close then
        bg.close = ns.closeButton(frame, function() frame.CloseButton:Click() end)
        bg.close:SetPoint("TOPRIGHT", -8, -8) -- same row as Bagnon's options button (TOPRIGHT -32, -8, 20 px)
      end
      bg.close:Show()
      frame:SetToplevel(true) -- a click brings it in front of the other windows on its layer (Bagnon's strata option)
      frame.CloseButton:SetAlpha(0)
      frame.CloseButton:EnableMouse(false)
    end,
    reset = function(bg)
      local frame = bg:GetParent()
      bg.close:Hide()
      frame:SetToplevel(false)
      frame.CloseButton:SetAlpha(1)
      frame.CloseButton:EnableMouse(true)
    end,
  }
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if ns.opt("bagnon.skin") then register() end
end)
