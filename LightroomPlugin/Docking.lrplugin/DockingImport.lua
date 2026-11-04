-- Docking 앱이 남긴 작업 파일을 읽어 폴더마다 라이트룸 가져오기를 실행한다.
-- 작업 파일: ~/Library/Application Support/Docking/lightroom/jobs/<id>.txt
--   mode<TAB>auto | ui          auto = 창 없이 가져오기, ui = 가져오기 창만 열기(설정이 안전하지 않을 때)
--   folder<TAB>/Volumes/.../2026/2026-10-14
--   file<TAB>/Volumes/.../2026/2026-10-14/P1029334.RW2   (가져온 뒤 확인할 파일)
-- 결과 파일: 같은 폴더의 <id>.result. 마지막 줄은 항상 DONE이다.
local LrTasks = import "LrTasks"
local LrApplication = import "LrApplication"
local LrFileUtils = import "LrFileUtils"
local LrPathUtils = import "LrPathUtils"
local LrDate = import "LrDate"

local DockingImport = {}
-- 작업은 한 번에 하나씩만 돌린다. 같은 플러그인 안에서는 이 모듈이 하나만 있으니 여기 둔다.
local busy = false

local function jobsDir()
  return LrPathUtils.getStandardFilePath("home") .. "/Library/Application Support/Docking/lightroom/jobs"
end

local function readJob(path)
  local mode, folders, files = "auto", {}, {}
  for line in io.lines(path) do
    local kind, value = line:match("^(%a+)\t(.+)$")
    if kind == "mode" then mode = value end
    if kind == "folder" then folders[#folders + 1] = value end
    if kind == "file" then files[#files + 1] = value end
  end
  return mode, folders, files
end

local function fileName(path)
  return path:match("([^/]+)$")
end

-- 같은 이름을 가진, 카탈로그에 이미 있는 다른 경로들. 카메라 파일 번호는 돌고 돌아서 예전 사진과 이름이 겹친다.
local function pathsNamed(catalog, path)
  local name = fileName(path)
  local paths = {}
  local photos = catalog:findPhotos {
    searchDesc = { criteria = "filename", operation = "==", value = name },
  }
  for _, photo in ipairs(photos or {}) do
    local other = photo:getRawMetadata("path")
    if other and other ~= path and fileName(other) == name then paths[other] = true end
  end
  return paths
end

-- 가져오기 전에 없던 같은 이름의 경로가 새로 생겼으면, 설정이 복사·이동이라 파일이 다른 데로 간 것이다.
local function landedElsewhere(catalog, path, before)
  for other in pairs(pathsNamed(catalog, path)) do
    if not before[other] then return other end
  end
  return nil
end

-- 아직 안 찾은 파일만 다시 찾는다. 찾은 파일은 목록에서 빼서 조회 횟수를 줄인다.
local function refreshFound(catalog, pending)
  local still = {}
  local foundNow = 0
  for _, path in ipairs(pending) do
    if catalog:findPhotoByPath(path) then foundNow = foundNow + 1 else still[#still + 1] = path end
  end
  return still, foundNow
end

-- 폴더 안에서 같은 이름(확장자만 다른)의 파일이 몇 개인지 센다. RAW+JPG 짝을 찾는 데 쓴다.
local function baseNameCounts(folder)
  local counts = {}
  for path in LrFileUtils.files(folder) do
    local base = LrPathUtils.removeExtension(LrPathUtils.leafName(path))
    counts[base] = (counts[base] or 0) + 1
  end
  return counts
end

-- 파일을 제자리 그대로 카탈로그에 등록한다. 이렇게 넣은 RAW에는 JPG가 묶이지 않는다.
-- 그새 가져오기로 들어온 파일은 건드리지 않고 LATE로 남긴다. 다시 넣으려 하면 "failed to import photo"가 난다.
local function addInPlace(catalog, paths, report)
  for _, path in ipairs(paths) do
    if catalog:findPhotoByPath(path) then
      report("LATE " .. path)
    else
      local okAdd, errAdd = LrTasks.pcall(function()
        catalog:withWriteAccessDo("Docking", function() catalog:addPhoto(path) end, { timeout = 60 })
      end)
      if okAdd and catalog:findPhotoByPath(path) then
        report("ADDED " .. path)
      else
        report("MISSING " .. path .. " err=" .. tostring(errAdd))
      end
    end
  end
end

local function runJob(jobId, report)
  local base = jobsDir()
  local jobPath = base .. "/" .. jobId .. ".txt"
  if not LrFileUtils.exists(jobPath) then
    report("ERROR job file missing " .. jobPath)
    return
  end
  local catalog = LrApplication.activeCatalog()
  report("CATALOG " .. tostring(catalog:getPath()))
  local mode, folders, files = readJob(jobPath)

  -- 밖이라 NAS가 안 붙었거나 드라이브가 빠져 있으면 폴더를 못 읽는다. 실패로 끝내지 않고 대기로 돌려서
  -- 드라이브가 다시 붙었을 때 Docking이 다시 알리게 한다.
  for _, folder in ipairs(folders) do
    if LrFileUtils.exists(folder) ~= "directory" then
      report("WAIT unavailable " .. folder)
      return "wait"
    end
  end

  if mode == "ui" then
    -- 설정이 안전하지 않으면 창 없이 가져오지 않는다. 가져오기 창을 열어 사용자가 "추가"를 고르게 한다.
    local parent = folders[1] and LrPathUtils.parent(folders[1]) or nil
    for _, folder in ipairs(folders) do
      if parent and folder:sub(1, #parent + 1) ~= parent .. "/" then parent = LrPathUtils.parent(parent) end
    end
    catalog:triggerImportUI(parent or folders[1])
    report("UI " .. tostring(parent or folders[1]))
    return
  end

  local jobStarted = LrDate.currentTime()
  for index, folder in ipairs(folders) do
    local pending = {}
    for _, path in ipairs(files) do
      if path:sub(1, #folder + 1) == folder .. "/" then pending[#pending + 1] = path end
    end
    local expected = #pending
    local found = 0
    local stillMissing
    stillMissing, found = refreshFound(catalog, pending)
    pending = stillMissing
    -- 짝이 없는 파일(RAW 없는 JPG, 동영상 등)은 가져오기로 묶을 게 없으니 바로 등록한다.
    -- 라이트룸 가져오기가 이런 JPG를 건너뛰어서, 시도마다 90초씩 기다리느라 몇 분씩 멈춰 있었다.
    if #pending > 0 then
      local counts = baseNameCounts(folder)
      local paired, single = {}, {}
      for _, path in ipairs(pending) do
        local base = LrPathUtils.removeExtension(fileName(path))
        if (counts[base] or 0) > 1 then paired[#paired + 1] = path else single[#single + 1] = path end
      end
      addInPlace(catalog, single, report)
      pending = paired
    end
    -- 앞 폴더 가져오기가 마무리될 시간을 준다. 진행 중에 요청하면 라이트룸이 무시한다.
    if index > 1 then LrTasks.sleep(5) end
    local stopped = false
    local before = {}
    for _, path in ipairs(pending) do before[path] = pathsNamed(catalog, path) end
    for attempt = 1, 3 do
      if #pending == 0 or stopped then break end
      local ok, err = LrTasks.pcall(function()
        catalog:triggerImportFromPathWithPreviousSettings(folder)
      end)
      report("TRIGGER " .. folder .. " attempt=" .. attempt .. " ok=" .. tostring(ok) .. " err=" .. tostring(err))
      -- 첫 진행이 보일 때까지는 90초, 그 뒤로는 60초 동안 늘지 않으면 이번 시도는 끝난 것으로 본다.
      -- 계속 늘고 있으면 작업 전체 상한까지 기다린다. NAS에서 천 장 넘게 가져오면 30분을 넘기기도 한다.
      local started = LrDate.currentTime()
      local lastChange = started
      local progressed = false
      repeat
        LrTasks.sleep(3)
        local countBefore = #pending
        local newly
        pending, newly = refreshFound(catalog, pending)
        found = found + newly
        if #pending ~= countBefore then
          progressed = true
          lastChange = LrDate.currentTime()
        end
        local idle = LrDate.currentTime() - lastChange
      until #pending == 0 or (progressed and idle > 60) or (not progressed and idle > 90) or LrDate.currentTime() - jobStarted > 3600
      -- 파일이 제자리에 그대로 있는지, 다른 경로로 들어가지 않았는지 확인한다. 이상하면 여기서 멈춘다.
      for _, path in ipairs(pending) do
        if not LrFileUtils.exists(path) then
          report("ERROR moved " .. path)
          stopped = true
        else
          local other = landedElsewhere(catalog, path, before[path] or {})
          if other then
            report("ERROR copied-elsewhere " .. path .. " -> " .. other)
            stopped = true
          end
        end
        if stopped then break end
      end
    end
    report("FOLDER " .. folder .. " found=" .. found .. " expected=" .. expected)
    if stopped then
      report("ERROR stopped because Lightroom's import settings move or copy files")
      return
    end
    -- 가져오기가 끝까지 빠뜨린 파일만 제자리에 직접 등록한다.
    addInPlace(catalog, pending, report)
    -- 작업 하나가 너무 오래 붙잡지 않게 전체 상한을 둔다.
    if LrDate.currentTime() - jobStarted > 3600 then
      report("ERROR job took more than an hour, stopping")
      return
    end
  end
end

-- 한 작업을 처리한다. 백그라운드 작업 안에서 불러야 한다. 에러가 나도 DONE을 남긴다.
function DockingImport.run(jobId)
  while busy do LrTasks.sleep(2) end
  busy = true
  local base = jobsDir()
  local resultPath = base .. "/" .. jobId .. ".result"
  -- 이미 끝난 작업은 다시 하지 않는다. 끝나지 않은 채 오래 방치된 결과는 처음부터 다시 한다.
  if LrFileUtils.exists(resultPath) then
    local text = ""
    local existing = io.open(resultPath, "r")
    if existing then text = existing:read("*a") or ""; existing:close() end
    local attrs = LrFileUtils.fileAttributes(resultPath) or {}
    local age = LrDate.currentTime() - (attrs.fileModificationDate or LrDate.currentTime())
    if text:find("\nDONE") or text:find("^DONE") or age < 900 then
      busy = false
      return
    end
  end
  local out = io.open(resultPath, "w")
  if not out then
    busy = false
    return
  end
  local function report(line)
    out:write(line .. "\n")
    out:flush()
  end
  -- 예상 못 한 오류는 30초 쉬고 두 번 더 해 본다. 이미 들어간 파일은 다시 넣지 않으니 처음부터 다시 해도 된다.
  local tries = 3
  for try = 1, tries do
    local ok, outcome = LrTasks.pcall(runJob, jobId, report)
    if ok and outcome == "wait" then
      -- 결과를 지워서 아직 안 한 작업으로 남긴다.
      out:close()
      LrFileUtils.delete(resultPath)
      busy = false
      return
    end
    if ok then break end
    if try == tries then
      report("ERROR " .. tostring(outcome))
    else
      report("RETRY try=" .. try .. " " .. tostring(outcome))
      LrTasks.sleep(30)
    end
  end
  report("DONE")
  out:close()
  busy = false
end

-- 작업 파일의 file 줄에 있는 사진을 "모든 사진"에서 선택한다. 결과는 <id>.result에 남긴다.
function DockingImport.select(jobId)
  local base = jobsDir()
  local _, _, files = readJob(base .. "/" .. jobId .. ".txt")
  local catalog = LrApplication.activeCatalog()
  local photos = {}
  for _, path in ipairs(files) do
    local photo = catalog:findPhotoByPath(path)
    if photo then photos[#photos + 1] = photo end
  end
  local out = io.open(base .. "/" .. jobId .. ".result", "w")
  if #photos > 0 then
    catalog:setActiveSources { catalog.kAllPhotos }
    -- 보기가 바뀔 시간을 준 다음 선택한다.
    LrTasks.sleep(2)
    catalog:setSelectedPhotos(photos[1], photos)
    LrTasks.sleep(1)
  end
  -- 실제로 선택된 사진을 다시 읽어서 남긴다. 이 목록이 맞을 때만 정리한다.
  local targets = catalog:getTargetPhotos()
  if out then
    out:write("SELECTED " .. #targets .. " wanted " .. #files .. "\n")
    for _, photo in ipairs(targets) do
      out:write("TARGET " .. tostring(photo:getRawMetadata("path")) .. "\n")
    end
    out:write("DONE\n")
    out:close()
  end
end

-- 작업 파일의 file 줄에 있는 사진이 지금 카탈로그에 있는지 센다. 결과는 <id>.verify에 남긴다.
-- 가져오기 창만 열어 준 작업은 사용자가 다 넣었는지 알 수 없어서, Docking이 나중에 이걸로 확인한다.
function DockingImport.verify(jobId)
  local base = jobsDir()
  local jobPath = base .. "/" .. jobId .. ".txt"
  if not LrFileUtils.exists(jobPath) then return end
  local _, _, files = readJob(jobPath)
  local catalog = LrApplication.activeCatalog()
  local found, missing = 0, {}
  for _, path in ipairs(files) do
    if catalog:findPhotoByPath(path) then found = found + 1 else missing[#missing + 1] = path end
  end
  local out = io.open(base .. "/" .. jobId .. ".verify", "w")
  if not out then return end
  out:write("FOUND " .. found .. " expected=" .. #files .. "\n")
  for _, path in ipairs(missing) do out:write("MISSING " .. path .. "\n") end
  out:write("DONE\n")
  out:close()
end

-- 대기 중인 작업(끝나지 않은 것)을 전부 차례로 처리한다.
function DockingImport.runWaiting()
  local base = jobsDir()
  if not LrFileUtils.exists(base) then return end
  local ids = {}
  for path in LrFileUtils.files(base) do
    local id = LrPathUtils.leafName(path):match("^(.+)%.txt$")
    if id then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    DockingImport.run(id)
  end
end

return DockingImport
