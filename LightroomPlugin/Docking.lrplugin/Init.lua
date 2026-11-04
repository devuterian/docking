-- 라이트룸이 이 플러그인을 읽으면 표시 파일을 남긴다. Docking은 이걸 보고 verify 같은 새 동작을 써도 되는지 안다.
-- 예전 플러그인은 verify를 몰라서 가져오기로 처리한다(가져오기 창이 뜰 수 있다).
local LrPathUtils = import "LrPathUtils"
local LrFileUtils = import "LrFileUtils"
local dir = LrPathUtils.getStandardFilePath("home") .. "/Library/Application Support/Docking/lightroom/jobs"
LrFileUtils.createAllDirectories(dir)
local out = io.open(dir .. "/plugin.loaded", "w")
if out then
  out:write("verify\n")
  out:close()
end
