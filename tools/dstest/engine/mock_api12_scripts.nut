// API 12 (NewDark T2 v1.28 / SS2 v2.49) service members for lane ND-S tests: scripts, paths, UI, bridge.
// The default mock.nut stays API 11. A test loads this file with dofile() and wraps its API 12 part in
// WithApi12(function(){ ... }): the services below are swapped in for the call and restored afterwards,
// even when the body throws, so a failing test cannot leak API 12 into the next one.

// Version.GetModPath(sref, which): ::gMockModPaths is the mod path list; an index past its end yields "" (S_FALSE).
::gMockModPaths <- []

// A mock service's _get throws on unknown names, getclass() included, so its class cannot be extended. Instead a
// wrapper class carries only the API 12 members (so HasEngine sees them) and forwards every other name to the
// API 11 instance, bound to it.
local function _Extend(orig, members) {
	local cls = class {
		_orig = null
		constructor(o) { _orig = o }
		function _get(k) {
			local v = _orig[k]
			return typeof v == "function" ? v.bindenv(_orig) : v
		}
	}
	foreach (k, v in members) cls[k] <- v
	return cls(orig)
}

local function _Api12Services() {
	return {
		Version = _Extend(::Version, {
			function GetModPath(sref, which = -1) {
				local v = (which >= 0 && which < ::gMockModPaths.len()) ? ::gMockModPaths[which] : ""	// -1 (all, joined): format unknown, not mocked
				sref.set(v)
				return v == "" ? 1 : 0
			}
		})
		Camera = _Extend(::Camera, {
			function LockMovement(locked) { ::World.Trace("Camera", "LockMovement", [locked]) }
		})
		Link = _Extend(::Link, {
			function BroadcastOnAllLinksMany(...) { ::World.Trace("Link", "BroadcastOnAllLinksMany", vargv) }
		})
	}
}

// Runs fn with the API 12 services; consts maps const-table names to values for the call (e.g. opt-in switches).
::WithApi12 <- function (fn, consts = {}) {
	local root = ::getroottable(), ct = ::getconsttable()
	local saved = {}, savedConsts = {}
	foreach (name, svc in _Api12Services()) {
		saved[name] <- root[name]
		root[name] = svc
	}
	foreach (k, v in consts) {
		savedConsts[k] <- ct[k]
		ct[k] = v
	}
	::DScript._EngineHas.clear()
	::DScript._FileLocCache.clear()
	local restore = function () {
		foreach (name, svc in saved) root[name] = svc
		foreach (k, v in savedConsts) ct[k] = v
		::DScript._EngineHas.clear()
		::DScript._FileLocCache.clear()
		::gMockModPaths = []
	}
	try fn()
	catch (e) {
		restore()
		throw e
	}
	restore()
}

// Sets const-table values for fn only, on the default API 11 mock.
::WithConsts <- function (consts, fn) {
	local ct = ::getconsttable(), savedConsts = {}
	foreach (k, v in consts) {
		savedConsts[k] <- ct[k]
		ct[k] = v
	}
	::DScript._EngineHas.clear()
	try fn()
	catch (e) {
		foreach (k, v in savedConsts) ct[k] = v
		throw e
	}
	foreach (k, v in savedConsts) ct[k] = v
}
