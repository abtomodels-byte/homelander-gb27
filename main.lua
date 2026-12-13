local state = {
  enabled = false,
  laser = false,
  flySpeed = 28,
  boostSpeed = 60,
  laserRange = 140,
  laserDps = 120,
  burnSeconds = 5,
}

-- Сверь имена функций с dump.lua из GoreBox Modding API, если движок обновился
local API = {
  onChat = nil,       -- подписка на отправку сообщения в чат
  onTick = nil,       -- покадровое обновление (dt)
  getPlayer = nil,    -- возвращает локального игрока
  getCamera = nil,    -- возвращает позицию и forward-вектор взгляда
  setVelocity = nil,  -- (player, vx, vy, vz)
  setGravity = nil,   -- (player, enabled)
  raycast = nil,      -- (ox, oy, oz, dx, dy, dz, range) -> hit
  drawBeam = nil,     -- (x1, y1, z1, x2, y2, z2, r, g, b, width)
  applyDamage = nil,  -- (target, amount, ignite)
  ignite = nil,       -- (target, seconds)
  notify = nil,       -- вывод сообщения игроку
}

local function say(msg)
  if API.notify then
    API.notify("[Homelander] " .. msg)
  else
    print("[Homelander] " .. msg)
  end
end

local function handleCommand(text)
  local cmd = string.lower((text or ""):match("^%s*(.-)%s*$"))
  if cmd == "!hl" then
    state.enabled = not state.enabled
    if not state.enabled then
      state.laser = false
    end
    local p = API.getPlayer and API.getPlayer()
    if p and API.setGravity then
      API.setGravity(p, not state.enabled)
    end
    say(state.enabled and "Режим Хоумлендера ВКЛ" or "Режим Хоумлендера ВЫКЛ")
  elseif cmd == "!laser" then
    if not state.enabled then
      state.enabled = true
    end
    state.laser = not state.laser
    say(state.laser and "Лазер из глаз ВКЛ" or "Лазер из глаз ВЫКЛ")
  end
end

local function onUpdate(dt)
  if not state.enabled then return end
  local p = API.getPlayer and API.getPlayer()
  local cam = API.getCamera and API.getCamera()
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
            API.applyDamage(hit.target, state.laserDps * (dt or 0.016), true)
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

if API.onChat then API.onChat(handleCommand) end
if API.onTick then API.onTick(onUpdate) end
