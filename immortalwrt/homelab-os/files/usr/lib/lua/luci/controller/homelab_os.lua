module("luci.controller.homelab_os", package.seeall)

local http = require "luci.http"

function index()
	entry({"admin", "services", "homelab-os"}, call("jump"), _("HomeLab OS"), 95).dependent = true
end

function jump()
	local host = http.getenv("HTTP_HOST") or http.getenv("SERVER_NAME") or ""
	host = host:match("^%[([^%]]+)%]") or host:match("^([^:]+)") or ""
	local target
	if host:match("^[%w%.%-]+$") then
		target = "https://" .. host .. ":8443/"
	elseif host:match("^[%x:]+$") then
		target = "https://[" .. host .. "]:8443/"
	else
		http.status(400, "Bad Request")
		http.write("HomeLab OS: invalid Host header\n")
		return
	end
	http.redirect(target)
end
