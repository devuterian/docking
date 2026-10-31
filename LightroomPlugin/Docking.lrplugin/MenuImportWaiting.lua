local LrTasks = import "LrTasks"
local DockingImport = require "DockingImport"
LrTasks.startAsyncTask(function() DockingImport.runWaiting() end)
