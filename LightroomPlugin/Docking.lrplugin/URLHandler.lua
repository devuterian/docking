-- lightroom://com.marierie.docking.oss/import?job=<id>   작업 파일의 폴더를 가져온다
-- lightroom://com.marierie.docking.oss/select?job=<id>   작업 파일의 file 줄에 있는 사진을 선택한다(정리용)
-- lightroom://com.marierie.docking.oss/verify?job=<id>   작업 파일의 사진이 카탈로그에 있는지 센다
local LrTasks = import "LrTasks"
local DockingImport = require "DockingImport"

return {
  URLHandler = function(url)
    local job = url:match("[?&]job=([%w%-_]+)")
    LrTasks.startAsyncTask(function()
      if url:find("/select", 1, true) and job then
        DockingImport.select(job)
      elseif url:find("/verify", 1, true) and job then
        DockingImport.verify(job)
      elseif job then
        DockingImport.run(job)
      else
        DockingImport.runWaiting()
      end
    end)
  end,
}
