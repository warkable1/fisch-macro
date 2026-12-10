-- Fisch Macro | Matcha
-- F1 master toggle; P opens/closes the Zero-inspired menu.
-- Custom implementation. WR@ITH Zero-inspired UI is loaded separately.
-- Matcha-specific GUI compatibility; no bundled WR@ITH fishing engine.
-- Starts OFF. Auto Fish casts; Assistant never casts or re-equips.
-- Optional Hybrid Perfect requires Matcha Hybrid Mode.
local TITLE="Fisch Macro"
local function say(s,seconds)
 print("["..TITLE.."] "..tostring(s))
 if type(notify)=="function" then pcall(notify,tostring(s),TITLE,seconds or 4) end
end
local function safe(fn,...)
 if type(fn)~="function" then return nil end
 local ok,a,b=pcall(fn,...)
 if ok then return a,b end
end
local function prop(o,k)
 if not o then return nil end
 local ok,v=pcall(function() return o[k] end)
 if ok then return v end
end
local function find(o,k)
 return safe(prop(o,"FindFirstChild"),o,k)
end
local function kids(o)
 local k=safe(prop(o,"GetChildren"),o)
 return type(k)=="table" and k or {}
end
local function finite(x) return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function clock() return tick()*1000 end
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local function player() return prop(Players,"LocalPlayer") end
local function character()
 local p=player()
 return prop(p,"Character") or find(workspace,prop(p,"Name"))
end
local function gui()
 local p=player()
 return safe(prop(p,"FindFirstChildOfClass"),p,"PlayerGui") or find(p,"PlayerGui")
end
local function focused()
 if type(isrbxactive)~="function" then return true end
 local ok,v=pcall(isrbxactive); return not ok or v~=false
end
local CFG={
 mode="Auto Fish", cast="Short (timed)", target=97, leadMs=12,
 shortHold=300, rodKey="T", shakeMs=100, reelSwitchMs=55, castTimeout=12000,
 biteTimeout=12000, postCatch=450, recovery=true, autoShake=true, autoShakeFallback=true, powerFallback=true,
 prediction=7.5, gain=0.45, damping=34, derivative=0.55,
 neutral=.5, tolerance=.008, edge=.06,
}
local default={}
for k,v in pairs(CFG) do default[k]=v end
local OFF={Position=1296, Size=1328, Enabled=1220, Visible=1453}
local oldOFF={Position=1280,Size=1312,Enabled=1204,Visible=1437}
local offStatus="Built-in defaults"
local offBusy=false
local function address(o)
 local a=tonumber(prop(o,"Address"))
 if finite(a) and a>4096 then return a end
end
local function read(kind,a)
 if not finite(a) or a<=4096 then return nil end
 local v=tonumber(safe(memory_read,kind,a))
 if finite(v) then return v end
end
local function refreshOffsets()
 if offBusy then return end
 offBusy=true; offStatus="Refreshing..."
 task.spawn(function()
  local ok,err=pcall(function()
   local url="https://offsets.imtheo.lol/offsets.hpp"
   local raw=safe(httpget,url)
   if type(raw)~="string" then raw=safe(prop(game,"HttpGet"),game,url) end
   if type(raw)~="string" then offStatus="Refresh unavailable; using built-in offsets"; return end
   local ns,count=nil,0
   local map={["GuiObject.Position"]="Position",["GuiObject.Size"]="Size",
    ["GuiObject.Visible"]="Visible",["GuiObject.ScreenGui_Enabled"]="Enabled",["ScreenGui.Enabled"]="Enabled"}
   for line in (raw.."\n"):gmatch("([^\n]*)\n") do
    ns=line:match("namespace%s+([%w_]+)%s*{") or ns
    local name,value=line:match("([%w_]+)%s*=%s*(0x[%da-fA-F]+)")
    local key=name and map[(ns or "").."."..name]
    local n=tonumber(value)
    if key and finite(n) and n>=64 and n<65536 then OFF[key]=n; count=count+1 end
   end
   offStatus="Offset fields refreshed: "..count
  end)
  if not ok then offStatus="Offset refresh failed: "..tostring(err) end
  offBusy=false
 end)
end
local function flag(o,name)
 if not o then return false end
 local v=prop(o,name)
 if type(v)=="boolean" then return v end
 local a=address(o)
 if a then
  local n=read("byte",a+OFF[name])
  if n~=nil then return n~=0 end
  local old=read("byte",a+oldOFF[name])
  if old~=nil then return old~=0 end
 end
 -- Matcha proxies may omit visibility metadata. A real GUI child is still required.
 return true
end
local function dim(o,kind,axis,alternate)
 local p=prop(prop(o,kind),axis)
 local s,b=prop(p,"Scale"),prop(p,"Offset")
 if finite(s) then return s,finite(b) and b or 0 end
 local a=address(o)
 if not a then return nil end
 local offset=(alternate and oldOFF or OFF)[kind]
 local n=a+offset+(axis=="Y" and 8 or 0)
 return read("float",n),read("int32",n+4) or read("int",n+4) or 0
end
local function coord(o,key,axis)
 local v=prop(prop(o,key),axis)
 if finite(v) then return v end
end
local function center(o)
 local p,w=coord(o,"AbsolutePosition","X"),coord(o,"AbsoluteSize","X")
 if finite(p) and finite(w) and w>0 then return p+w/2 end
end
local function visible(o)
 return flag(o,"Visible")
end
local function activeReel(g)
 local out={}
 local direct=find(g,"reel")
 if direct then out[1]=direct end
 for _,v in ipairs(kids(g)) do
  if prop(v,"Name")=="reel" then
   local seen=false
   for _,u in ipairs(out) do if u==v or (address(u) and address(u)==address(v)) then seen=true end end
   if not seen then out[#out+1]=v end
  end
 end
 local bars={}
 for _,r in ipairs(out) do
  if flag(r,"Enabled") then
   local bar=find(r,"bar")
   local fish,control=find(bar,"fish"),find(bar,"playerbar")
   if fish and control then
    bars[#bars+1]={bar=bar,fish=fish,control=control,progress=find(find(bar,"progress"),"bar"),id=address(bar) or bar}
   end
  end
 end
 return bars
end
local function shakePrompt(g)
 local ui=find(g,"shakeui"); local zone=find(ui,"safezone")
 return flag(ui,"Enabled") and visible(zone) and visible(find(zone,"button"))
end
local function geometry(ctx)
 local bar,fish,control=ctx.bar,ctx.fish,ctx.control
 -- Reference coordinate system: actual reel endpoints and control markers.
 local left,right=coord(find(bar,"licon"),"AbsolutePosition","X"),coord(find(bar,"ricon"),"AbsolutePosition","X")
 local fp=coord(fish,"AbsolutePosition","X")
 local a,b=coord(find(control,"left"),"AbsolutePosition","X"),coord(find(control,"right"),"AbsolutePosition","X")
 local cp=(a and b and (a+b)/2) or coord(find(control,"xboxcontrol"),"AbsolutePosition","X") or coord(control,"AbsolutePosition","X")
 if left and right and fp and cp and right-left>15 then
  local f,c=(fp-left)/(right-left),(cp-left)/(right-left)
  if f>=-.35 and f<=1.35 and c>=-.35 and c<=1.35 then return f,c,left,"markers" end
 end
 -- Use actual pixel geometry if markers are missing.
 local bp,bw=coord(bar,"AbsolutePosition","X"),coord(bar,"AbsoluteSize","X")
 local f,c=center(fish),center(control)
 if bp and bw and bw>15 and f and c then
  local fn,cn=(f-bp)/bw,(c-bp)/bw
  if fn>=-.35 and fn<=1.35 and cn>=-.35 and cn<=1.35 then return fn,cn,bp,"pixels" end
 end
 -- Original script's scale-based layout as the final fallback.
 for _,alt in ipairs({false,true}) do
  local fp,fo=dim(fish,"Position","X",alt)
  local fs=dim(fish,"Size","X",alt)
  local pp,po=dim(control,"Position","X",alt)
  local ps=dim(control,"Size","X",alt)
  if finite(fp) and finite(fs) and fs>0 and fs<=1.1 and finite(pp) and finite(ps) and ps>0 and ps<=1.1
   and fp>=-.35 and fp<=1.35 and pp>=-.35 and pp<=1.35 then
   local fa=coord(fish,"AnchorPoint","X") or 0
   local pa=coord(control,"AnchorPoint","X") or .5
   return fp+fs*(.5-fa),pp+ps*(.5-pa),bp or 0,alt and "legacy scales" or "scales"
  end
 end
end
local function fill(o,axis)
 if not o then return nil end
 local s,offset=dim(o,"Size",axis)
 if finite(s) and s>=0 and s<=1.5 then return clamp(s*100,0,100) end
 local a,b=coord(o,"AbsoluteSize",axis),coord(prop(o,"Parent"),"AbsoluteSize",axis)
 if a and b and b>0 and a/b<=1.5 then return clamp(a/b*100,0,100) end
 if finite(s) and s>=0 and s<=1 then return s*100 end
end
local function rod()
 for _,v in ipairs(kids(character())) do
  if prop(v,"ClassName")=="Tool" then
   local values,events=find(v,"values"),find(v,"events")
   if find(values,"state") or find(values,"casted") or find(events,"castAsync") or tostring(prop(v,"Name") or ""):lower():find("rod",1,true) then return v end
  end
 end
end
local function rodState(r) return tonumber(prop(find(find(r,"values"),"state"),"Value")) end
local function castBar()
 local root=find(find(character(),"HumanoidRootPart"),"power")
 if not root then return nil end
 local q={root}; local i=1
 while i<=#q and i<=8192 do
  for _,v in ipairs(kids(q[i])) do
   if prop(v,"Name")=="bar" and prop(v,"ClassName")=="Frame" then return v end
   q[#q+1]=v
  end
  i=i+1
 end
end

-- Owned input only; Assistant does not interfere with manual casting.
local held,keys={},{}
local lastReelSwitch={}
local lastKey={}
local function mouse(which,on)
 local fn
 if which==1 then if on then fn=mouse1press else fn=mouse1release end
 else if on then fn=mouse2press else fn=mouse2release end end
 if on then
  if held[which] then return end
  if type(fn)~="function" then error("Mouse input unavailable: "..which) end
  local ok,result=pcall(fn); if not ok or result==false then error("mouse input failed") end
  held[which]=true
 else
  if not held[which] then return end
  if type(fn)=="function" then pcall(fn) end
  held[which]=nil
 end
end
local function releaseMouse() mouse(1,false); mouse(2,false) end
local function releaseKeys(now,all)
 for vk,deadline in pairs(keys) do
  if all or now>=deadline then pcall(keyrelease,vk); keys[vk]=nil end
 end
end
local function releaseAll() releaseMouse(); releaseKeys(0,true) end
local function tap(vk,now,hold)
 if not vk or keys[vk] or (lastKey[vk] and now-lastKey[vk]<5) then return false end
 local ok,result=pcall(keypress,vk)
 if not ok or result==false then return false end
 keys[vk]=now+(hold or 18); lastKey[vk]=keys[vk]; return true
end
local function vk(k)
 k=tostring(k or ""):upper()
 if #k==1 then return k:byte() end
end

local S={phase="OFF",enabled=false,dead=false,caught=0,lost=0,uncertain=0,timeouts=0,
 activeMs=0,detail="Ready",progress=nil,power=nil,castResult=nil,geometry="--"}
local phaseAt=clock()
local controls={}
local cycle={}
local ignored={}
local hybridJob=nil
local generation=0
local function resetController() controls={}; lastReelSwitch={} end
local function transition(phase,now,detail)
 if S.phase~=phase then releaseAll(); phaseAt=now; S.phase=phase end
 if detail then S.detail=detail end
end
local function reset(now)
 releaseAll(); resetController()
 generation=generation+1
 cycle={started=now,lastShake=0,peak=0,samples=0,missing=nil,castStarted=nil,
  lastPct=nil,lastPctAt=nil,velocity=0,lastMotion=now,readyAt=nil}
 S.power=nil; S.progress=nil; S.geometry="--"
end
local function waitPhase(now)
 reset(now)
 transition(CFG.mode=="Assistant" and "WAIT" or "READY",now,
  CFG.mode=="Assistant" and "Waiting for your manual cast" or "Waiting for rod")
end
local uiToggle=nil
local synchronizing=false
local function setEnabled(value)
 value=value==true
 if value==S.enabled then return end
 S.enabled=value; reset(clock()); ignored={}
 if value then
  if type(setrobloxinput)=="function" then pcall(setrobloxinput,true) end
  waitPhase(clock())
 else transition("OFF",clock(),"Disabled") end
 if uiToggle and not synchronizing then
  synchronizing=true; safe(prop(uiToggle,"Set"),uiToggle,value); synchronizing=false
 end
 say(value and (CFG.mode.." enabled") or "Fishing disabled")
end
local function chooseMode(mode)
 if mode~="Assistant" and mode~="Auto Fish" then return end
 if mode~=CFG.mode then
  CFG.mode=mode
  if S.enabled then waitPhase(clock()) end
  say(mode.." selected")
 end
end
local function timeout(now,why)
 S.timeouts=S.timeouts+1; releaseAll(); resetController()
 S.detail=why
 if CFG.mode=="Assistant" then waitPhase(now); return end
 if not CFG.recovery then setEnabled(false); S.detail=why; return end
 generation=generation+1
 cycle.recoveryStep=0; cycle.lastEquip=0
 transition("RECOVER",now,why)
end
local function startReel(now)
 reset(now); transition("REEL",now,"Tracking fish")
end
local function startShake(now)
 reset(now); transition("SHAKE",now,"Shaking")
end
local function startBite(now,pct)
 S.castResult=pct; releaseAll()
 transition("BITE",now,"Waiting for bite")
end

-- Optional Matcha Hybrid mode uses the same cast API as the reference script.
-- There is no other remote invocation in this revision.
local function hybridCast(now,r)
 if hybridJob then
  if now-hybridJob.at>CFG.castTimeout then timeout(now,"Hybrid cast still awaiting response") end
  return
 end
 if type(ishybridenabled)=="function" and safe(ishybridenabled)==false then
  setEnabled(false); S.detail="Enable Matcha Hybrid Mode or select Perfect (input)"; say(S.detail,7); return
 end
 local net=find(find(safe(prop(game,"GetService"),game,"ReplicatedStorage"),"packages"),"Net")
 local remote=find(net,"RF/FishingRod/Cast")
 if not remote or type(prop(remote,"InvokeServer"))~="function" then
  setEnabled(false); S.detail="Hybrid cast unavailable; select input casting"; say(S.detail,7); return
 end
 local state=rodState(r)
 if state and state~=3 then
  if now-phaseAt>CFG.castTimeout then timeout(now,"Waiting for rod state "..state) end
  return
 end
 local job={at=now,generation=generation}; hybridJob=job
 transition("HYBRID",now,"Requesting perfect cast")
 task.spawn(function()
  if not S.enabled or S.dead or CFG.mode~="Auto Fish" or generation~=job.generation then
   if hybridJob==job then hybridJob=nil end; return
  end
  local ok,result=pcall(function() return remote:InvokeServer(100,true) end)
  if hybridJob==job then hybridJob=nil end
  if S.dead or not S.enabled or CFG.mode~="Auto Fish" or generation~=job.generation or S.phase~="HYBRID" then return end
  if ok and result~=false then startBite(clock(),100)
  else timeout(clock(),"Hybrid cast rejected: "..tostring(result)) end
 end)
end

-- The reference reads the power UI only after a genuine cast begins.
-- Input mode measures rise speed and predicts release latency rather than
-- always holding 300 ms; if the bar cannot be read, it never claims perfection.
local function castTick(now)
 if CFG.mode~="Auto Fish" then waitPhase(now); return end
 if not rod() then timeout(now,"Rod disappeared before cast"); return end
 if not cycle.castStarted then
  cycle.castStarted=now; cycle.lastMotion=now
  mouse(1,true)
 end
 local age=now-cycle.castStarted
 if CFG.cast=="Short (timed)" then
  if age>=CFG.shortHold then startBite(now,nil) end
  return
 end
 local bar=castBar()
 local pct=fill(bar,"Y")
 if finite(pct) then
  S.power=pct
  if cycle.lastPct then
   local elapsed=math.max(1,now-cycle.lastPctAt)
   local change=pct-cycle.lastPct
   if math.abs(change)>.15 then
    local rate=change/elapsed
    cycle.velocity=cycle.velocity*.45+rate*.55
    cycle.lastMotion=now
    cycle.samples=cycle.samples+1
    if change>0 then cycle.rising=true end
   end
  end
  cycle.lastPct,cycle.lastPctAt=pct,now
  local target=CFG.cast=="Perfect (input)" and CFG.target or CFG.target
  local predicted=pct+math.max(0,cycle.velocity)*CFG.leadMs
  -- Require a moving, fresh bar, preventing leftover power UI from releasing
  -- the instant the next cast starts.
  if cycle.rising and cycle.samples>0 and age>=70
      and (pct>=target or (pct>=target-2.5 and predicted>=target)) then
   startBite(now,pct); return
  end
  -- If the sweep has already peaked, release only if it is still near target.
  if cycle.rising and cycle.velocity<0 and pct>=target-1 and age>=70 then
   startBite(now,pct); return
  end
 end
 if CFG.powerFallback and ((age>=math.max(850,CFG.shortHold) and (not bar or cycle.samples==0))
  or (age>2000 and now-cycle.lastMotion>1200)) then
  startBite(now,finite(S.power) and S.power or nil)
  S.detail="Power unreadable; timed fallback cast"
  return
 end
 if age>=CFG.castTimeout or (age>2500 and not bar) or (age>2500 and now-cycle.lastMotion>1800) then
  timeout(now,"Power bar unreadable or stuck; try Short or Hybrid Perfect")
 end
end

local function updateController(ctx,f,b,which,now,source)
 local id=ctx.id
 local st=controls[id]
 if not st then st={f=f,b=b,vf=0,vb=0,pwm=0,last=now}; controls[id]=st end
 local dt=clamp(now-st.last,1,100)/1000
 -- Normalize displacement to a 60 Hz reference step like the supplied macro.
 local factor=clamp((1/60)/dt,.15,4)
 local fv=(f-st.f)*factor; local bv=(b-st.b)*factor
 st.vf=fv; st.vb=bv
 st.f,st.b,st.last=f,b,now
 local err=f-b
 local predicted=f-(b+st.vb*CFG.prediction)
 local distance=math.max(0,math.abs(err)-CFG.tolerance)
 local reach=math.abs(st.vb)*8
 local arriving=err*st.vb>0 and reach>=distance
 local duty
 if b<CFG.edge and err>0 then duty=1
 elseif b>1-CFG.edge and err<0 then duty=0
 elseif math.abs(err)>CFG.tolerance and err*predicted>0 and not arriving then duty=err>0 and 1 or 0
 elseif arriving and reach>0 then
  local closeness=1-math.min(1,distance/reach)
  duty=err>0 and CFG.neutral*(1-closeness) or CFG.neutral+(1-CFG.neutral)*closeness
 else
  duty=clamp(CFG.neutral+CFG.gain*err+CFG.derivative*st.vf-CFG.damping*st.vb,0,1)
 end
 -- Time-based output with a minimum interval between transitions.
 -- Hysteresis and accumulated duty prevent frame-rate-driven click spam.
 local previous=held[which]==true
 local delta=clamp(dt*1000,1,100)
 local minInterval=CFG.reelSwitchMs
 st.credit=clamp((st.credit or 0)+(duty-(previous and 1 or 0))*delta,-minInterval,minInterval)
 local want=previous
 if duty>=.98 then want=true
 elseif duty<=.02 then want=false
 elseif st.credit>minInterval*.25 then want=true
 elseif st.credit<-minInterval*.25 then want=false end
 local elapsed=now-(lastReelSwitch[which] or -100000)
 if want~=previous and elapsed>=minInterval then
  mouse(which,want)
  lastReelSwitch[which]=now
  st.credit=0
 end
 S.geometry=source
 S.reelTrace=string.format("Fish %.3f | bar %.3f | %s",f,b,held[which] and "HOLD" or "RELEASE")
end
local function finish(now,complete)
 releaseAll(); resetController()
 if complete then S.caught=S.caught+1
 elseif cycle.peak and cycle.peak<=2 and cycle.samples>0 then S.lost=S.lost+1
 else S.uncertain=S.uncertain+1 end
 transition("DONE",now,complete and "Catch confirmed by reel bar" or "Reel ended")
end
local function reelTick(now,bars)
 if #bars==0 then
  releaseAll()
  cycle.missing=cycle.missing or now
  if now-cycle.missing>=250 then finish(now,cycle.complete==true) end
  return
 end
 cycle.missing=nil
 local valid,allComplete,total={},true,0
 for _,ctx in ipairs(bars) do
  local p=fill(ctx.progress,"X")
  if p then
   S.progress=p; cycle.peak=math.max(cycle.peak or 0,p); cycle.samples=cycle.samples+1
  end
  if not p or p<99 then allComplete=false end
  local f,b,left,source=geometry(ctx)
  if f and b then valid[#valid+1]={ctx=ctx,f=f,b=b,left=left or 0,source=source} end
 end
 if allComplete then
  for _,ctx in ipairs(bars) do ignored[ctx.id]=true end
  cycle.complete=true; finish(now,true); return
 end
 table.sort(valid,function(a,b) return a.left<b.left end)
 local occupied={}
 local lastLeft=nil
 for _,v in ipairs(valid) do
  if not lastLeft or math.abs(v.left-lastLeft)>2 or v.left==0 then
   total=total+1; if total>2 then break end
   occupied[total]=true
   updateController(v.ctx,v.f,v.b,total,now,v.source); lastLeft=v.left
  end
 end
 for i=1,2 do if not occupied[i] then mouse(i,false) end end
 if total==0 then
  S.detail="Reel detected; geometry unreadable"
  cycle.invalidAt=cycle.invalidAt or now
  if now-cycle.invalidAt>2500 then
   setEnabled(false); S.detail="Reel geometry unavailable; refresh offsets and check Unsafe LuaU"; say(S.detail,7)
  end
 else cycle.invalidAt=nil; S.detail="Tracking "..total.." reel bar"..(total==1 and "" or "s") end
end

local function liveBars(g)
 local bars=activeReel(g); local active,seen={},{}
 for _,ctx in ipairs(bars) do
  seen[ctx.id]=true
  if not ignored[ctx.id] then active[#active+1]=ctx end
 end
 for id in pairs(ignored) do if not seen[id] then ignored[id]=nil end end
 return active
end
local function engine(now)
 releaseKeys(now,false)
 local g=gui()
 if not g then releaseAll(); S.detail="Waiting for PlayerGui"; return end
 local bars=liveBars(g)
 local shake=shakePrompt(g)
 if S.phase=="REEL" then reelTick(now,bars); return end
 if #bars>0 then startReel(now); reelTick(now,bars); return end
 if shake then
  if S.phase~="SHAKE" then startShake(now) end
  if CFG.autoShake and now-cycle.lastShake>=CFG.shakeMs then
   if tap(13,now,25) then cycle.lastShake=now end
  end
  if now-phaseAt>60000 then timeout(now,"Shake stalled") end
  return
 elseif S.phase=="SHAKE" then
  releaseKeys(0,true)
  if CFG.mode=="Assistant" then waitPhase(now)
  elseif now-phaseAt>CFG.biteTimeout then timeout(now,"Shake ended without reel") end
  return
 end
 -- Hard Assistant invariant: the only input is above, in a visible minigame.
 if CFG.mode=="Assistant" then
  if S.phase~="WAIT" then waitPhase(now) end
  return
 end
 if S.phase=="DONE" then
  if now-phaseAt>=CFG.postCatch then waitPhase(now) end
 elseif S.phase=="WAIT" or S.phase=="OFF" then waitPhase(now)
 elseif S.phase=="READY" then
  if hybridJob then S.detail="Waiting for prior Hybrid cast"; return end
  local r=rod()
  if not r then
   if now-phaseAt>=CFG.castTimeout then setEnabled(false); S.detail="Rod not found; check equip key"; say(S.detail,6); return end
   if not cycle.lastEquip or now-cycle.lastEquip>=700 then
    tap(vk(CFG.rodKey),now,25); cycle.lastEquip=now
   end
   return
  end
  if cycle.lastEquip and now-cycle.lastEquip<240 then return end
  local state=rodState(r)
  if CFG.cast=="Hybrid Perfect" and state and state~=3 then
   S.detail="Waiting for rod state "..state
   if now-phaseAt>=CFG.castTimeout then timeout(now,"Rod not ready") end
   return
  end
  -- A completed reel may persist briefly; never cast directly into old UI.
  if next(ignored) then
   if now-phaseAt>CFG.castTimeout then timeout(now,"Completed reel did not close") end
   return
  end
  if CFG.cast=="Hybrid Perfect" then hybridCast(now,r)
  else reset(now); transition("CAST",now,"Charging cast"); castTick(now) end
 elseif S.phase=="CAST" then castTick(now)
 elseif S.phase=="HYBRID" then
  if now-phaseAt>=CFG.castTimeout then timeout(now,"Hybrid cast timed out") end
 elseif S.phase=="BITE" then
  -- Reference auto-fish still taps Enter during the bite window when the
  -- shake GUI cannot be read. This fallback is never used in Assistant.
  if CFG.autoShake and CFG.autoShakeFallback and now-phaseAt>=200 and now-cycle.lastShake>=CFG.shakeMs then
   if tap(13,now,25) then cycle.lastShake=now end
  end
  if now-phaseAt>=CFG.biteTimeout then timeout(now,"No bite detected") end
 elseif S.phase=="RECOVER" then
  if hybridJob then
   if now-phaseAt>=CFG.castTimeout then setEnabled(false); S.detail="Unresolved Hybrid request"; say(S.detail,6) end
   return
  end
  if cycle.recoveryStep==0 then
   tap(vk(CFG.rodKey),now,25); cycle.lastEquip=now; cycle.recoveryStep=rod() and 1 or 2
  elseif cycle.recoveryStep==1 and now-cycle.lastEquip>=450 then
   if not rod() then tap(vk(CFG.rodKey),now,25) end
   cycle.lastEquip=now; cycle.recoveryStep=2
  elseif cycle.recoveryStep==2 and now-cycle.lastEquip>=650 then waitPhase(now) end
 end
end

-- UI: this is the same Zero-inspired library used by the supplied script.
-- Only the UI library is loaded, not the reference macro or unrelated modules.
local UI_URL="https://raw.githubusercontent.com/onlywraith/zero-inspired/refs/heads/main/main.lua"
local Window,Library,modeWidget,castWidget
local labels={}
local connection
local menuError=nil
local UI_OWNED=false
local buildingUI=true
local fallbackText=nil
local fallbackOpen=false
local function unload()
 if S.dead then return end
 S.dead=true; S.enabled=false; generation=generation+1
 releaseAll()
 if connection then pcall(function() connection:Disconnect() end) end
 if fallbackText then pcall(function() fallbackText:Remove() end); fallbackText=nil end
 if Window then
  local w=Window; Window=nil
  if type(prop(w,"Destroy"))=="function" then pcall(function() w:Destroy() end)
  elseif type(prop(w,"Unload"))=="function" then pcall(function() w:Unload() end) end
 end
 if _G and _G.FischHostedUnload==unload then _G.FischHostedUnload=nil end
 say("Unloaded")
end
local function uiVisible()
 if Window then
  local v=safe(prop(Window,"IsVisible"),Window)
  if type(v)=="boolean" then return v end
  return false
 end
 return fallbackOpen
end
local function addLabel(group,key,text)
 local w=group:AddLabel({text=text})
 if key then labels[key]=w end
 return w
end
local function setLabel(key,text)
 local label=labels[key]
 if label then safe(prop(label,"SetText"),label,text) end
end
local function slider(group,name,key,min,max,step)
 group:AddSlider({text=name,flag="hosted_"..key,min=min,max=max,step=step,
  default=CFG[key],callback=function(v)
   local n=tonumber(v)
   if finite(n) then CFG[key]=clamp(n,min,max) end
  end})
end
local function toggle(group,name,key)
 return group:AddToggle({text=name,flag="hosted_"..key,default=CFG[key],
  callback=function(v) CFG[key]=v==true end})
end
local function options(group,name,key,values,onChange)
 return group:AddDropdown({text=name,flag="hosted_"..key,values=values,default=CFG[key],
  callback=function(v)
   for _,item in ipairs(values) do
    if v==item then if onChange then onChange(v) else CFG[key]=v end; return end
   end
  end})
end
local validModes={"Auto Fish","Assistant"}
local validCast={"Perfect (input)","Hybrid Perfect","Custom (input)","Short (timed)"}
local function validLibrary(lib)
 return type(lib)=="table" and not lib._dead and type(lib.CreateWindow)=="function"
end
local function getLibrary()
 local existing=_G and rawget(_G,"main")
 if validLibrary(existing) then return existing end
 local body=safe(prop(game,"HttpGet"),game,UI_URL)
 if type(body)~="string" or #body<500 then body=safe(httpget,UI_URL) end
 if type(body)~="string" or #body<500 then error("Zero UI download unavailable") end
 if type(loadstring)~="function" then error("loadstring unavailable") end
 -- Same rendering-event adjustment found in the supplied macro.
 body=body:gsub("RunService%.Heartbeat:Connect","RunService.RenderStepped:Connect")
 local chunk,err=loadstring(body)
 if not chunk then error(tostring(err)) end
 if _G then rawset(_G,"ZEROUI_RELOAD",true) end
 local ok,result=pcall(chunk)
 if _G then rawset(_G,"ZEROUI_RELOAD",nil) end
 if not ok then error(tostring(result)) end
 local lib=_G and rawget(_G,"main")
 if not validLibrary(lib) and validLibrary(result) then lib=result end
 if not validLibrary(lib) then error("Zero UI did not expose CreateWindow") end
 UI_OWNED=true
 return lib
end
local function buildUI()
 Library=getLibrary()
 local width,height=822,640
 local vp=prop(prop(workspace,"CurrentCamera"),"ViewportSize")
 local vw,vh=prop(vp,"X"),prop(vp,"Y")
 if finite(vw) and finite(vh) then
  width=math.floor(math.min(width,vw-30))
  height=math.floor(math.min(height,vh-30))
 end
 width=math.max(400,width); height=math.max(380,height)
 Window=Library:CreateWindow({id="fisch_macro_hosted",title="Fisch Macro",subtitle="Matcha | Auto Fish + Assistant",
  size={width,height},columns=2,toggleKey="P",config="fisch_macro_hosted.json",folder="UI/fisch_macro_hosted",
  captureInput=function() return true end,
  onUnload=function() if not S.dead and not buildingUI then Window=nil; unload() end end})
 local main=Window:AddTab("main","fishing")
 local cast=Window:AddTab("cast","fishing")
 local reel=Window:AddTab("reel","fishing")
 local stats=Window:AddTab("statistics","fishing")
 local recovery=Window:AddTab("recovery","settings")
 local diag=Window:AddTab("diagnostics","settings")
 local settings=Window:AddSettingsTab("settings","settings")
 local g=main:AddGroup("fishing mode",1)
 modeWidget=options(g,"mode","mode",validModes,chooseMode)
 uiToggle=g:AddToggle({text="enable fishing",flag="hosted_enabled",default=false,save=false,
  callback=function(v) if not synchronizing then setEnabled(v) end end})
 addLabel(g,nil,"F1 toggles the selected mode.")
 addLabel(g,nil,"P opens/closes the menu.")
 addLabel(g,nil,"Assistant: cast manually; shake and reel automatically.")
 addLabel(g,nil,"Auto Fish: casts, shakes, reels, repeats.")
 local live=main:AddGroup("live status",2)
 addLabel(live,"phase","Phase: OFF")
 addLabel(live,"detail","Ready")
 addLabel(live,"rod","Rod: --")
 addLabel(live,"progress","Reel: --")
 addLabel(live,"cast","Cast power: --")
 addLabel(live,"mode","Mode: Auto Fish")
 local c=cast:AddGroup("casting",1)
 castWidget=options(c,"cast mode","cast",validCast,function(v)
  CFG.cast=v
  if S.enabled then waitPhase(clock()) end
 end)
 slider(c,"Input target power (%)","target",85,100,1)
 slider(c,"Release lead (ms)","leadMs",0,40,1)
 slider(c,"Short cast hold (ms)","shortHold",50,1500,25)
 toggle(c,"Timed fallback if power unreadable","powerFallback")
 options(c,"Rod equip key","rodKey",{"T","1","2","3","4","5","6","7","8","9"})
 local castHelp=cast:AddGroup("cast information",2)
 addLabel(castHelp,nil,"Perfect (input): reads and predicts power.")
 addLabel(castHelp,nil,"Hybrid Perfect: uses the reference cast API.")
 addLabel(castHelp,nil,"Enable Matcha Hybrid Mode for Hybrid Perfect.")
 addLabel(castHelp,nil,"Short (timed): original cast timing.")
 addLabel(castHelp,nil,"Assistant does not use any casting settings.")
 addLabel(castHelp,"lastcast","Last release (est.): --")
 local rc=reel:AddGroup("tracking",1)
 slider(rc,"Prediction strength","prediction",0,20,.25)
 slider(rc,"Tracking gain","gain",.05,2,.025)
 slider(rc,"Velocity damping","damping",0,80,1)
 slider(rc,"Fish derivative","derivative",0,2,.05)
 slider(rc,"Minimum reel input interval (ms)","reelSwitchMs",20,180,5)
 local tuning=reel:AddGroup("control",2)
 slider(tuning,"Neutral hold","neutral",.15,.85,.025)
 slider(tuning,"Close tolerance","tolerance",.001,.08,.001)
 slider(tuning,"Edge boundary","edge",.01,.2,.005)
 addLabel(tuning,"geometry","Geometry: --")
 addLabel(tuning,"trace","Fish / bar: --")
 addLabel(tuning,nil,"Minimum input interval controls reel switching pace.")
 local rec=recovery:AddGroup("bite and recovery",1)
 toggle(rec,"Auto shake","autoShake")
 toggle(rec,"Auto Fish shake fallback","autoShakeFallback")
 toggle(rec,"Recover timed-out casts","recovery")
 slider(rec,"Shake interval (ms)","shakeMs",50,350,10)
 slider(rec,"Cast timeout (ms)","castTimeout",5000,30000,500)
 slider(rec,"Bite timeout (ms)","biteTimeout",5000,30000,500)
 slider(rec,"Post catch delay (ms)","postCatch",100,2500,50)
 local sh=recovery:AddGroup("mode behavior",2)
 addLabel(sh,nil,"Assistant never casts or changes hotbar slots.")
 addLabel(sh,nil,"Automation pauses while the menu is visible.")
 addLabel(sh,nil,"Auto Fish re-equips only when recovering.")
 local st=stats:AddGroup("session counters",1)
 addLabel(st,"caught","Caught: 0"); addLabel(st,"lost","Lost: 0")
 addLabel(st,"uncertain","Unconfirmed: 0"); addLabel(st,"timeouts","Timeouts: 0")
 local rates=stats:AddGroup("performance",2)
 addLabel(rates,"rate","Catch rate: --")
 addLabel(rates,"time","Fishing time: 0m")
 st:AddButton({text="Reset session",callback=function()
  S.caught,S.lost,S.uncertain,S.timeouts,S.activeMs=0,0,0,0,0
 end})
 local d=diag:AddGroup("diagnostics",1)
 addLabel(d,"offsets",offStatus)
 addLabel(d,"api","Unsafe LuaU: "..(type(memory_read)=="function" and "available" or "missing"))
 addLabel(d,"ui","UI: Zero-inspired")
 addLabel(d,"diagdetail","Last state: --")
 d:AddButton({text="Refresh offsets",callback=refreshOffsets})
 d:AddButton({text="Print diagnostics",callback=function()
  local g=gui(); local bars=liveBars(g)
  print("["..TITLE.."] phase="..S.phase.." mode="..CFG.mode.." cast="..CFG.cast.." detail="..S.detail)
  print("["..TITLE.."] rod="..tostring(prop(rod(),"Name")).." state="..tostring(rodState(rod())).." gui="..tostring(g~=nil)
   .." reels="..#bars.." shake="..tostring(shakePrompt(g)).." geometry="..S.geometry.." offsets="..offStatus)
  print("["..TITLE.."] "..(S.reelTrace or "No reel tracking sample"))
  say("Diagnostics printed")
 end})
 local dg=diag:AddGroup("offset details",2)
 addLabel(dg,"offsetvalues","Position / Size: --")
 addLabel(dg,nil,"Offsets are data-only and refresh automatically.")
 addLabel(dg,nil,"A failed update does not prevent the menu loading.")
 local resetg=main:AddGroup("controls",2)
 resetg:AddButton({text="Unload script",callback=unload})
 -- The library saves its own settings. Do not carry over the old macro's config.
 pcall(function() Window:SelectTab("main") end)
 pcall(function() Window:LoadSettings() end)
 -- Always require explicit F1 after loading settings.
 S.enabled=false; reset(clock()); transition("OFF",clock(),"Disabled")
 if uiToggle then synchronizing=true; safe(prop(uiToggle,"Set"),uiToggle,false); synchronizing=false end
 pcall(function() Window:SetVisible(false) end)
end
local function fallback()
 if fallbackText then pcall(function() fallbackText:Remove() end); fallbackText=nil end
 if fallbackOpen and Drawing and type(Drawing.new)=="function" then
  local ok,o=pcall(Drawing.new,"Text")
  if ok and o then
   fallbackText=o
   pcall(function()
    o.Position=Vector2.new(50,120); o.FontSize=18; o.Color=Color3.fromRGB(235,240,250)
    o.Outline=true; o.Visible=true
   end)
  end
 end
end
local function renderFallback()
 if fallbackText then pcall(function()
  fallbackText.Text=TITLE.." | UI fallback\nP: close | F1: enable | F2: mode | F3: cast\n"..CFG.mode.." / "..CFG.cast.."\n"..S.phase.." - "..S.detail
 end) end
end
local was={}
local function edge(v)
 local down=safe(iskeypressed,v)==true
 local result=down and not was[v]; was[v]=down; return result
end
local function renderStatus()
 setLabel("phase","Phase: "..S.phase)
 setLabel("detail",S.detail)
 setLabel("rod","Rod: "..tostring(prop(rod(),"Name") or "--"))
 setLabel("progress","Reel: "..(S.progress and string.format("%.1f%%",S.progress) or "--"))
 setLabel("cast","Cast power: "..(S.power and string.format("%.1f%%",S.power) or "--"))
 setLabel("mode","Mode: "..CFG.mode)
 setLabel("lastcast","Last release (est.): "..(S.castResult and string.format("%.1f%%",S.castResult) or "--"))
 setLabel("geometry","Geometry: "..S.geometry)
 setLabel("trace",S.reelTrace or "Fish / bar: --")
 setLabel("caught","Caught: "..S.caught)
 setLabel("lost","Lost: "..S.lost)
 setLabel("uncertain","Unconfirmed: "..S.uncertain)
 setLabel("timeouts","Timeouts: "..S.timeouts)
 setLabel("rate",string.format("Catch rate: %.1f / hr",S.activeMs>0 and S.caught*3600000/S.activeMs or 0))
 setLabel("time",string.format("Fishing time: %.1fm",S.activeMs/60000))
 setLabel("offsets",offStatus)
 setLabel("offsetvalues","Position / Size: "..OFF.Position.." / "..OFF.Size)
 setLabel("diagdetail","Last state: "..S.detail)
 renderFallback()
end
if _G then
 if type(_G.FischHostedUnload)=="function" then pcall(_G.FischHostedUnload) end
 if type(_G.FischV5Unload)=="function" then pcall(_G.FischV5Unload) end
 if type(_G.FischV41Unload)=="function" then pcall(_G.FischV41Unload) end
 if type(_G.FischV4Unload)=="function" then pcall(_G.FischV4Unload) end
 if type(_G.FischV3Unload)=="function" then pcall(_G.FischV3Unload) end
 if type(_G.FischAutoFishV2Unload)=="function" then pcall(_G.FischAutoFishV2Unload) end
 _G.FischHostedUnload=unload
end
-- Let the old script's owner unload it manually; do not touch its saved settings.
local ok,err=pcall(buildUI)
if not ok then
 menuError=tostring(err)
 if Window then
  local w=Window; Window=nil
  if type(prop(w,"Destroy"))=="function" then pcall(function() w:Destroy() end) end
 end
 say("Zero UI unavailable; fallback F2 selects mode. "..menuError,8)
end
buildingUI=false
local lastFrame,lastEngine,lastDraw,pausedAt=nil,0,0,nil
local busy=false
local function frame()
 local now=clock()
 local dt=lastFrame and clamp(now-lastFrame,0,250) or 0; lastFrame=now
 releaseKeys(now,false)
 if edge(112) then setEnabled(not S.enabled) end
 if not Window then
  if edge(80) then fallbackOpen=not fallbackOpen; fallback() end
  if edge(113) then chooseMode(CFG.mode=="Auto Fish" and "Assistant" or "Auto Fish") end
  if edge(114) then
   local i=1; for j,v in ipairs(validCast) do if v==CFG.cast then i=j end end
   CFG.cast=validCast[i%#validCast+1]
   if S.enabled then waitPhase(now) end
   say(CFG.cast)
  end
  if edge(116) then unload(); return end
 end
 if now-lastDraw>=250 then lastDraw=now; renderStatus() end
 if not S.enabled or S.dead then pausedAt=nil; return end
 if uiVisible() or not focused() then
  S.detail=uiVisible() and "Paused: close menu with P to fish" or "Paused: Roblox is not focused"
  if not pausedAt then
   pausedAt=now
   -- Opening a menu during a cast releases the script-owned mouse,
   -- so the cast may already be in the water; wait rather than recast.
   if S.phase=="CAST" and held[1] then startBite(now,S.power) end
  end
  releaseAll(); resetController(); return
 end
 if pausedAt then
  local gap=now-pausedAt; pausedAt=nil; phaseAt=phaseAt+gap
  for _,k in ipairs({"started","lastShake","castStarted","lastPctAt","lastMotion","lastEquip","missing","invalidAt"}) do
   if cycle[k] and cycle[k]>0 then cycle[k]=cycle[k]+gap end
  end
  resetController(); dt=0
 end
 S.activeMs=S.activeMs+dt
 -- Read power as fast as available; reel at approximately 60 Hz.
 local interval=S.phase=="CAST" and 7 or 15
 if now-lastEngine>=interval then lastEngine=now; engine(now) end
end
connection=RunService.Heartbeat:Connect(function()
 if S.dead or busy then return end
 busy=true
 local ok,err=pcall(frame)
 busy=false
 if not ok then
  releaseAll(); setEnabled(false); S.detail=tostring(err)
  say("Fishing paused after error: "..tostring(err),7)
 end
end)
refreshOffsets()
say("Loaded OFF. P = menu; F1 = toggle. Select Assistant or Auto Fish.",6)
