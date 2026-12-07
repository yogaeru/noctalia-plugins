--!nonstrict
-- Shared UI math and container styling primitives.

local M = {}

--- Clamp a 0..100 percentage value into 0..1.
function M.pct(v: number?): number
  if v == nil then
    return 0
  end
  return math.clamp(v / 100, 0, 1)
end

--- Map a 20C..100C temperature reading into 0..1 for arc visualization.
function M.tempFrac(tempC: number?): number
  if tempC == nil then
    return 0
  end
  return math.clamp((tempC - 20) / 80, 0, 1)
end

--- Scale a base corner radius by the shell's configured corner radius scale.
function M.scaledRadius(appearance, base: number, maxRadius: number?): number
  local scale = appearance and appearance.cornerRadiusScale
  if scale == nil then
    scale = 1.0
  end
  local r = math.max(0, math.floor(base * scale + 0.5))
  if maxRadius then
    return math.min(maxRadius, r)
  end
  return r
end

--- Apply standard dashboard card background, radius, and optional border styling.
function M.cardFrame(appearance, props)
  props.fill = props.fill or "surface_container"
  props.radius = M.scaledRadius(appearance, 12)
  if not appearance or appearance.cardBorders ~= false then
    props.border = "outline_variant/0.35"
    props.borderWidth = 1
  end
  return props
end

return M
