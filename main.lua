local state = {
  enabled = false,
  laser = false,
  punch = false,
  grabbed = nil,
  nearTarget = nil,
  hudVisible = false,
  flySpeed = 28,
  boostSpeed = 60,
  laserRange = 140,
  laserDps = 120,
  burnSeconds = 5,
  grabRange = 12,
  grabDistance = 3.2,
  chokeDps = 45,
  punchRange = 5.5,
  punchDamage = 9999,
  punchForce = 85,
  ripRange = 4.5,
  ripForce = 24,
  clapRange = 10,
  clapForce = 55,
  clapDamage = 60,
  fartRadius = 2.2,
  fartRadChance = 0.03,
  fartRadDps = 18,
  fartRadSeconds = 6,
}

local LIMBS = {
  { id = "head", label = "Голова" },
  { id = "left_arm", label = "Левая рука" },
  { id = "right_arm", label = "Правая рука" },
  { id = "left_leg", label = "Левая нога" },
  { id = "right_leg", label = "Правая нога" },
}

local ABILITY_ITEMS = {
  { id = "hl_flight", label = "Полёт Хоумлендера", cmd = "!hl" },
  { id = "hl_laser", label = "Лазер из глаз", cmd = "!laser" },
  { id = "hl_grab", label = "Захват и удушение", cmd = "!grab" },
  { id = "hl_punch", label = "Мега-удар кулаком", cmd = "!punch" },
  { id = "hl_clap", label = "Хлопок руками", cmd = "!clap" },
  { id = "hl_fart", label = "Пук", cmd = "!fart" },
}

-- Сверь имена функций с dump.lua из GoreBox Modding API, если движок обновился
local API = {
  onChat = nil,         -- подписка на отправку сообщения в чат
  onTick = nil,         -- покадровое обновление (dt)
  onPunch = nil,        -- событие удара кулаком (target)
  onSpawn = nil,        -- событие спавна игрока (player)
  getPlayer = nil,      -- возвращает локального игрока
  getCamera = nil,      -- возвращает позицию и forward-вектор взгляда
  getNearby = nil,      -- (x, y, z, radius) -> список сущностей
  giveItem = nil,       -- (player, itemId, label, onUse)
  setVelocity = nil,    -- (entity, vx, vy, vz)
  setPosition = nil,    -- (entity, x, y, z)
  setGravity = nil,     -- (entity, enabled)
  raycast = nil,        -- (ox, oy, oz, dx, dy, dz, range) -> hit
  drawBeam = nil,       -- (x1, y1, z1, x2, y2, z2, r, g, b, width)
  applyDamage = nil,    -- (target, amount, ignite)
  ignite = nil,         -- (target, seconds)
  applyRadiation = nil, -- (target, dps, seconds)
  playSound = nil,      -- (soundId, x, y, z)
  dismember = nil,      -- (target, limbId, impulse)
  showHud = nil,        -- (title, items, onSelect)
  hideHud = nil,        -- ()
  notify = nil,         -- вывод сообщения игроку
}

local handleCommand

local function say(msg)
  if API.notify then
    API.notify("[Homelander] " .. msg)
  else
    print("[Homelander] " .. msg)
  end
end

local function grantInventoryAbilities(player)
  local p = player or (API.getPlayer and API.getPlayer())
  if not p or not API.giveItem then return end
  for _, item in ipairs(ABILITY_ITEMS) do
    API.giveItem(p, item.id, item.label, function()
      handleCommand(item.cmd)
    end)
  end
end

local function ripLimb(limbId)
  local target = state.grabbed or state.nearTarget
  if not target then
    say("Подойди ближе к NPC")
    return
  end
  if API.dismember then
    API.dismember(target, limbId, state.ripForce)
  elseif API.applyDamage then
    API.applyDamage(target, 150, false)
  end
  say("Оторвана часть: " .. limbId)
end

local function updateRipHud(cam)
  local target = state.grabbed
  if not target and cam and cam.pos and cam.forward and API.raycast then
    local hit = API.raycast(
      cam.pos.x, cam.pos.y, cam.pos.z,
      cam.forward.x, cam.forward.y, cam.forward.z,
      state.ripRange
    )
    target = hit and hit.target or nil
  end

  state.nearTarget = target
  if target and not state.hudVisible then
    state.hudVisible = true
    if API.showHud then
      API.showHud("Выбор части тела", LIMBS, ripLimb)
    end
  elseif not target and state.hudVisible then
    state.hudVisible = false
    if API.hideHud then
      API.hideHud()
    end
  end
end

local function doMegaPunch(explicitTarget)
  local cam = API.getCamera and API.getCamera()
  if not cam or not cam.pos or not cam.forward then return end

  local ox, oy, oz = cam.pos.x, cam.pos.y, cam.pos.z
  local dx, dy, dz = cam.forward.x, cam.forward.y, cam.forward.z
  local target = explicitTarget

  if not target and API.raycast then
    local hit = API.raycast(ox, oy, oz, dx, dy, dz, state.punchRange)
    target = hit and hit.target or nil
  end
  if not target then return end

  if API.applyDamage then
    API.applyDamage(target, state.punchDamage, false)
  end
  if API.setVelocity then
    API.setVelocity(
      target,
      dx * state.punchForce,
      (dy + 0.35) * state.punchForce,
      dz * state.punchForce
    )
  end
end

local function doClap()
  local cam = API.getCamera and API.getCamera()
  if not cam or not cam.pos or not cam.forward then return end
  if API.playSound then
    API.playSound("sonic_clap", cam.pos.x, cam.pos.y, cam.pos.z)
  end
  if API.getNearby then
    local list = API.getNearby(cam.pos.x, cam.pos.y, cam.pos.z, state.clapRange) or {}
    for _, target in ipairs(list) do
      if API.applyDamage then
        API.applyDamage(target, state.clapDamage, false)
      end
      if API.setVelocity then
        API.setVelocity(
          target,
          cam.forward.x * state.clapForce,
          0.3 * state.clapForce,
          cam.forward.z * state.clapForce
        )
      end
    end
  end
  say("Хлопок руками!")
end

local function doFart()
  local cam = API.getCamera and API.getCamera()
  if cam and cam.pos and API.playSound then
    API.playSound("fart", cam.pos.x, cam.pos.y, cam.pos.z)
  end

  local isRadioactive = math.random() < state.fartRadChance
  if isRadioactive then
    if cam and cam.pos and API.getNearby then
      local list = API.getNearby(cam.pos.x, cam.pos.y, cam.pos.z, state.fartRadius) or {}
      for _, target in ipairs(list) do
        if API.applyRadiation then
          API.applyRadiation(target, state.fartRadDps, state.fartRadSeconds)
        elseif API.applyDamage then
          API.applyDamage(target, state.fartRadDps * state.fartRadSeconds, false)
        end
      end
    end
    say("Пффф... РАДИАЦИЯ вблизи!")
  else
    say("Пффф!")
  end
end

handleCommand = function(text)
  local cmd = string.lower((text or ""):match("^%s*(.-)%s*$"))
  if cmd == "!hl" or cmd == "!h" then
    state.enabled = not state.enabled
    if not state.enabled then
      state.laser = false
      state.grabbed = nil
    end
    local p = API.getPlayer and API.getPlayer()
    if p and API.setGravity then
      API.setGravity(p, not state.enabled)
    end
    say(state.enabled and "Режим Хоумлендера ВКЛ" or "Режим Хоумлендера ВЫКЛ")
  elseif cmd == "!laser" or cmd == "!l" then
    if not state.enabled then
      state.enabled = true
    end
    state.laser = not state.laser
    say(state.laser and "Лазер из глаз ВКЛ" or "Лазер из глаз ВЫКЛ")
  elseif cmd == "!grab" or cmd == "!g" then
    if state.grabbed then
      if API.setGravity then
        API.setGravity(state.grabbed, true)
      end
      state.grabbed = nil
      say("Цель отпущена")
    else
      local cam = API.getCamera and API.getCamera()
      if cam and cam.pos and cam.forward and API.raycast then
        local hit = API.raycast(
          cam.pos.x, cam.pos.y, cam.pos.z,
          cam.forward.x, cam.forward.y, cam.forward.z,
          state.grabRange
        )
        if hit and hit.target then
          state.grabbed = hit.target
          if API.setGravity then
            API.setGravity(state.grabbed, false)
          end
          say("Захват и удушение ВКЛ")
        end
      end
    end
  elseif cmd == "!punch" or cmd == "!p" then
    state.punch = not state.punch
    if state.punch then
      doMegaPunch(nil)
    end
    say(state.punch and "Мега-удар кулаком ВКЛ" or "Мега-удар кулаком ВЫКЛ")
  elseif cmd == "!clap" or cmd == "!c" then
    doClap()
  elseif cmd == "!fart" or cmd == "!f" then
    doFart()
  elseif cmd:sub(1, 5) == "!rip " then
    local part = cmd:sub(6):match("^%s*(.-)%s*$")
    for _, limb in ipairs(LIMBS) do
      if limb.id == part then
        ripLimb(limb.id)
        return
      end
    end
    say("Части: head, left_arm, right_arm, left_leg, right_leg")
  end
end

local function onUpdate(dt)
  local step = dt or 0.016
  local cam = API.getCamera and API.getCamera()
  updateRipHud(cam)

  if state.grabbed and cam and cam.pos and cam.forward then
    local gx = cam.pos.x + cam.forward.x * state.grabDistance
    local gy = cam.pos.y + cam.forward.y * state.grabDistance + 0.35
    local gz = cam.pos.z + cam.forward.z * state.grabDistance
    if API.setPosition then
      API.setPosition(state.grabbed, gx, gy, gz)
    end
    if API.setVelocity then
      API.setVelocity(state.grabbed, 0, 0, 0)
    end
    if API.applyDamage then
      API.applyDamage(state.grabbed, state.chokeDps * step, false)
    end
  end

  if not state.enabled then return end
  local p = API.getPlayer and API.getPlayer()
  if not p or not cam then return end

  if API.setVelocity and cam.forward then
    local speed = cam.boosting and state.boostSpeed or state.flySpeed
    API.setVelocity(
      p,
      cam.forward.x * speed,
      cam.forward.y * speed,
      cam.forward.z * speed
    )
  end

  if state.laser and cam.pos and cam.forward then
    local ox, oy, oz = cam.pos.x, cam.pos.y, cam.pos.z
    local dx, dy, dz = cam.forward.x, cam.forward.y, cam.forward.z
    local ex = ox + dx * state.laserRange
    local ey = oy + dy * state.laserRange
    local ez = oz + dz * state.laserRange

    if API.raycast then
      local hit = API.raycast(ox, oy, oz, dx, dy, dz, state.laserRange)
      if hit and hit.point then
        ex, ey, ez = hit.point.x, hit.point.y, hit.point.z
        if hit.target then
          if API.applyDamage then
            API.applyDamage(hit.target, state.laserDps * step, true)
          end
          if API.ignite then
            API.ignite(hit.target, state.burnSeconds)
          end
        end
      end
    end

    if API.drawBeam then
      API.drawBeam(ox, oy, oz, ex, ey, ez, 1.0, 0.08, 0.05, 0.14)
end
end
end
math.randomseed(os.time())
grantInventoryAbilities(nil)
if API.onSpawn then API.onSpawn(grantInventoryAbilities) end
if API.onChat then API.onChat(handleCommand) end
if API.onTick then API.onTick(onUpdate) end
if API.onPunch then
API.onPunch(function(target)
if state.punch then
doMegaPunch(target)
end
end)
end
