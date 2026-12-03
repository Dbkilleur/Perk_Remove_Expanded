
local PR_LEFT  = -64
local PR_TOP   = 184
local PR_WIDTH = 300
local PR_SIZE  = 17
local PR_RGB   = 0xd2d6dc

local C=rawget(_G,"CLUA")
local H=rawget(_G,"xhash") or rawget(_G,"PushXHash") or (type(C)=="table" and C.PushXHash)
local HD=rawget(_G,"xhashdvar") or rawget(_G,"PushXHashDvar") or (type(C)=="table" and C.PushXHashDvar)
if type(H)~="function" or type(HD)~="function" then return end
local function cachedHash(native)
    local cache={}
    return function(name)
        local value=cache[name]
        if value==nil then value=native(name);cache[name]=value end
        return value
    end
end
H,HD=cachedHash(H),cachedHash(HD)
local old=rawget(_G,"PerkRemovePrompt")
if old then old.enabled=false;if old.clear then pcall(old.clear) end end
local S={enabled=true,ticks=0}
local REMOVE_UI_SOUND = "ui_zm_core_purchase_success"
rawset(_G,"PerkRemovePrompt",S)

local function get(object,key)
    if object==nil then return nil end
    local plain,value=pcall(function()return object[key]end)
    if plain and value~=nil then return value end
    local ok,hashed=pcall(function()return object[H(key)]end)
    if ok then return hashed end
    return nil
end
local function invoke(object,key,...)
    local f=get(object,key)
    if type(f)=="function" then return f(...) end
end
local function call(object,key,...)
    local f=get(object,key)
    if type(f)=="function" then return f(object,...) end
end
local function read(name)
    local value=invoke(rawget(_G,"Dvar"),"GetDvarString",HD(name))
    if value~=nil then return tostring(value) end
end
local function inMatch()
    return invoke(rawget(_G,"Engine"),"InFrontend")==false
end
local function newElement(kind)
    local f=get(get(rawget(_G,"LUI"),kind),"new")
    if type(f)~="function" then error("Native "..kind.." constructor unavailable",0) end
    return f()
end
local function passive(element)
    call(element,"SetHandleMouse",false);call(element,"setFocusable",false)
end

local function clear()
    if S.frame then pcall(call,S.frame,"closeTree") end
    S.frame=nil;S.parent=nil;S.text=nil;S.last=nil;S.visible=false
end
local function hide()
    if S.frame and S.visible then call(S.frame,"SetAlpha",0,0) end
    S.visible=false;S.last=nil
end
local function parentFor(root)
    if type(get(root,"addElement"))~="function" then return nil end
    for _=1,16 do
        local parent=call(root,"getParent")
        if not parent or parent==root then break end
        root=parent
    end
    return root
end
local function displayParent()
    return parentFor(invoke(get(rawget(_G,"LUI"),"UIRoot"),"GetRootForControllerIndex",0))
end


local LANGUAGE_OVERRIDE = "auto"
local AUTO_FALLBACK = "fr"
local translations = {
    en="Press to remove perk", fr="Appuyer pour retirer l'atout",
    de="Drücken, um Extra zu entfernen", es="Pulsa para quitar la ventaja",
    it="Premi per rimuovere il vantaggio", pt="Pressione para remover a vantagem",
    pl="Naciśnij, aby usunąć atut", ru="Нажмите, чтобы убрать перк",
    ja="押してパークを外す", ko="눌러 특전 제거", zh="按下以移除特长",
    zht="按下以移除特長", ar="اضغط لإزالة الميزة", tr="Avantajı kaldırmak için bas",
    cs="Stisknutím odeberete perk", nl="Druk om de perk te verwijderen"
}
local aliases={english="en",french="fr",francais="fr",["français"]="fr",german="de",deutsch="de",spanish="es",italian="it",portuguese="pt",brazilian="pt",polish="pl",russian="ru",japanese="ja",korean="ko",chinese="zh",simplifiedchinese="zh",traditionalchinese="zht",arabic="ar",turkish="tr",czech="cs",dutch="nl"}
local function languageCode(v)
    if type(v)~="string" then return nil end
    v=v:lower():gsub("^%s+",""):gsub("%s+$","")
    if v=="zh-tw" or v=="zh_hant" or v=="zh-hant" or v=="zh_tw" then return "zht" end
    local exact=aliases[v] or v
    if translations[exact] then return exact end
    local prefix=v:match("^(%a%a)[_-]")
    if prefix and translations[prefix] then return prefix end
end
local function localLanguage()
    if translations[LANGUAGE_OVERRIDE] then return LANGUAGE_OVERRIDE end
    for _,name in ipairs({"loc_language","loc_languageName","ui_language","language"}) do
        local ok,value=pcall(read,name)
        if ok then local code=languageCode(value);if code then return code end end
    end
    for _,name in ipairs({"GetLanguage","GetCurrentLanguage","GetLanguageName","GetCurrentLanguageName"}) do
        local ok,value=pcall(invoke,rawget(_G,"Engine"),name)
        if ok then local code=languageCode(value);if code then return code end end
    end
    return AUTO_FALLBACK
end

local wfInstructions = {
    fr="Double cliquez sur un atout pour le retirer", en="Double click on a perk to remove it",
    de="Extra doppelt anklicken, um es zu entfernen", es="Haz doble clic en una ventaja para quitarla",
    it="Fai doppio clic su un vantaggio per rimuoverlo", pt="Clique duas vezes em uma vantagem para removê-la",
    pl="Kliknij dwukrotnie atut, aby go usunąć", ru="Дважды нажмите на перк, чтобы убрать его",
    ja="パークをダブルクリックして外す", ko="특전을 더블 클릭하여 제거", zh="双击特长以移除",
    zht="雙擊特長以移除", ar="انقر مرتين على الميزة لإزالتها", tr="Kaldırmak için avantaja çift tıkla",
    cs="Dvojitým kliknutím odeberete perk", nl="Dubbelklik op een perk om deze te verwijderen"
}

local wfMenuNames={"ZMPerkChoiceMenu","ZMPerkChoice","CPPerkChoiceMenu","CPPerkChoice","PerkChoiceMenu","PerkChoice","ZMWunderfizzMenu","ZMWunderfizz","WunderfizzMenu","Wunderfizz","ZombiesPerkChoiceMenu","ZombiesPerkChoice","ZMPerkMachineMenu","ZMPerkMachineChoiceMenu","ZMPerkSelectionMenu","ZombiesWunderfizzMenu","PerkSelectionMenu","ZM_PerkChoiceMenu","ZombiesPerkMachineMenu","ZmPerkChoiceMenu"}
local function safeCall(obj,key,...)
    local ok,a,b,c,d=pcall(call,obj,key,...)
    if ok then return a,b,c,d end
end
local function safeInvoke(obj,key,...)
    local ok,a,b,c,d=pcall(invoke,obj,key,...)
    if ok then return a,b,c,d end
end
local function uiId(el)
    local id=get(el,"id") or get(el,"menuName") or safeCall(el,"getId") or safeCall(el,"GetId")
    return type(id)=="string" and id:lower() or ""
end
local function visibleElement(el)
    local a=safeCall(el,"getAlpha")
    if type(a)~="number" then a=safeCall(el,"GetAlpha") end
    if type(a)=="number" and a<=0.01 then return false end
    local v=safeCall(el,"isVisible")
    if v==false then return false end
    return true
end
local function treeText(el)
    local t=safeCall(el,"getText") or safeCall(el,"GetText")
    return type(t)=="string" and t or ""
end
local function hasWfName(t)
    t=t:lower()
    return t:find("wunderfizz",1,true)~=nil or t:find("perkchoice",1,true)~=nil or t:find("perk_choice",1,true)~=nil
end
local function findNative(root,predicate,limit)
    local stack={root}; local visited={}; local n=0
    while #stack>0 and n<(limit or 1600) do
        local el=table.remove(stack)
        if el and not visited[el] and el~=S.frame and el~=S.wfFrame and el~=S.timer and el~=S.wfVisFrame and el~=(S.wf and S.wf.label) then
            visited[el]=true; n=n+1
            if visibleElement(el) then
                if predicate(el) then return el end
                local child=safeCall(el,"getFirstChild") or safeCall(el,"GetFirstChild") or get(el,"firstChild")
                local siblings={}; local count=0
                while child and not siblings[child] and count<256 do
                    siblings[child]=true; count=count+1; stack[#stack+1]=child
                    child=safeCall(child,"getNextSibling") or safeCall(child,"GetNextSibling") or get(child,"nextSibling")
                end
            end
        end
    end
end
local function wfCursorState()
    local engine=rawget(_G,"Engine")
    local known=false
    for _,name in ipairs({"IsMouseCursorVisible","IsMouseCursorEnabled","IsCursorVisible"}) do
        local value=safeInvoke(engine,name,0)
        if value==true then return true end
        if value==false then known=true end
    end
    if known then return false end
end
local function wfName(value,depth)
    depth=depth or 0
    if value==nil or depth>3 then return nil end
    for _,name in ipairs(wfMenuNames) do
        if value==name or value==H(name) or (type(value)=="string" and value:lower()==name:lower()) then return name end
    end
    if type(value)=="table" or type(value)=="userdata" then
        local id=get(value,"id") or get(value,"menuName") or safeCall(value,"getId") or safeCall(value,"GetId")
        if id==value then return nil end
        return id and wfName(id,depth+1) or nil
    end
    if type(value)=="string" and hasWfName(value) then return value end
end
local function wfNativeTree(parent)
    local title,header,menu
    findNative(parent,function(el)
        local text=treeText(el):upper():gsub("^%s+",""):gsub("%s+$","")
        if text=="DER WUNDERFIZZ" then title=el end
        if text:find("ESSENCE(S)",1,true) or text:find("ESSENCE:",1,true) or text:find("ESSENCE :",1,true) or text:find("ESSENCES:",1,true) then header=el end
        local name=wfName(el)
        if name then
            local id=tostring(name):lower()
            if id:find("menu",1,true) or id:find("choice",1,true) then menu=el end
        end
        return (title and header)~=nil
    end,2200)
    return title~=nil and header~=nil, menu
end
local function wfMenuOpen(parent)
    local near=read("pr_wf_near")=="1"
    if not near then
        S.wfTreeParent=nil;S.wfTreeMenu=nil;S.wfTreeTitle=nil;S.wfTreeScan=nil


        return false
    end
    if S.wfTreeParent~=parent or not S.wfTreeScan or S.ticks-S.wfTreeScan>=3 then
        S.wfTreeParent=parent;S.wfTreeScan=S.ticks
        S.wfTreeTitle,S.wfTreeMenu=wfNativeTree(parent)
    end
    local tree=S.wfTreeMenu~=nil and visibleElement(S.wfTreeMenu)
    local title=S.wfTreeTitle==true
    local opened=tree or title


    return opened
end
local function hideWf()
    if S.wfFrame then safeCall(S.wfFrame,"SetAlpha",0,0) end
    if S.wfGuide then safeCall(S.wfGuide,"SetAlpha",0,0) end
    for _,label in ipairs(S.wfLabels or {}) do safeCall(label,"SetAlpha",0,0) end
    S.wfLastPrices=nil
    S.wfShown=false
end
local function clearWf()
    if S.wfFrame then safeCall(S.wfFrame,"closeTree") end
    S.wfFrame=nil; S.wfLabels=nil; S.wfGuide=nil; S.wfParent=nil; S.wfShown=false;S.wfLastPrices=nil;S.wfLastLang=nil
end
local function textLabel(parent,l,r,t,b,size,rgb)
    local el=newElement("UIStyledText")
    call(el,"SetAnchorsAndPosition",0,0,0,0,l,r,t,b)
    local fonts=rawget(_G,"FONT_HANDLE")
    local font=get(fonts,"SecondaryRegular") or get(fonts,"TertiaryMedium") or get(fonts,"PrimaryRegular")
    if font then call(el,"SetFont",font) end
    call(el,"SetFontSize",size*(tonumber(rawget(_G,"_PT")) or 1))
    call(el,"SetRGB",rgb);call(el,"SetAlignment",0);passive(el)
    call(parent,"addElement",el)
    return el
end
local function buildWf(parent)
    clearWf()
    local frame=newElement("UIElement")
    call(frame,"SetAnchorsAndPosition",0,0,0,0,0,624,0,1080)
    call(frame,"setPriority",1200);passive(frame);call(parent,"addElement",frame)
    call(frame,"SetAlpha",0,0)
    S.wfFrame=frame;S.wfParent=parent;S.wfLabels={}
    S.wfGuide=textLabel(frame,52,580,952,982,20,0xd9ecff)
    for index=1,14 do
        local col=(index-1)%4;local row=math.floor((index-1)/4)
        local l=110+120*col;local top=435+150*row
        local label=textLabel(frame,l,l+96,top,top+24,18,0x68efaa)
        call(label,"SetAlignment",0)
        call(label,"SetAlpha",0,0)
        S.wfLabels[index]=label
    end
end
local function updateWf(parent)
    if not wfMenuOpen(parent) then hideWf();return false end
    if S.wfParent~=parent or not S.wfFrame then buildWf(parent) end
    if not S.language or S.ticks%120==1 then S.language=localLanguage() end
    local lang=S.language or "fr"
    if S.wfLastLang~=lang then
        call(S.wfGuide,"setText",wfInstructions[lang] or wfInstructions.en)
        S.wfLastLang=lang
    end
    local raw=read("pr_wf_prices") or ""
    if raw~=S.wfLastPrices then
        local prices={}
        for idx,amount in raw:gmatch("(%d+):(%d+);") do
            idx=tonumber(idx);amount=tonumber(amount)
            if idx and idx>=1 and idx<=14 and amount then prices[idx]=amount end
        end
        for index,label in ipairs(S.wfLabels) do
            local amount=prices[index]
            if amount~=nil then
                call(label,"setText","+"..amount);call(label,"SetAlpha",1,0)
            else call(label,"SetAlpha",0,0) end
        end
        S.wfLastPrices=raw
    end
    if not S.wfShown then call(S.wfFrame,"SetAlpha",1,0);call(S.wfGuide,"SetAlpha",1,0);S.wfShown=true end
    return true
end
local function updateRemoveSound()
    local seq=read("pr_ui_remove_sequence")
    if not seq or seq=="" then return end
    if S.removeSeq and seq~=S.removeSeq and seq~="0" then
        local engine=rawget(_G,"Engine")
        local f=get(engine,"PlaySound")
        local ok,result=false,nil
        if type(f)=="function" then
            ok,result=pcall(f,REMOVE_UI_SOUND)
            if not ok or result==false then ok,result=pcall(f,H(REMOVE_UI_SOUND)) end
        end

    end
    S.removeSeq=seq
end

local WF={seq=0,installed=false,status="WAIT",lastIndex=nil}
S.wf=WF
local function installWunderfizz()
    if WF.installed then return end
    local engine=rawget(_G,"Engine")
    local original=get(engine,"NotifyServer")
    if type(original)~="function" then return end
    local wrapped=function(...)
        if S.enabled and tostring((select(1,...)))=="perk_choice_purchase" then
            local index=tonumber((select(2,...)))
            if index and index>=1 and index<=99 and index==math.floor(index) then
                S.wfClicked=true;S.wfCloseBlock=false
                local ok=pcall(function()
                    local setter=get(rawget(_G,"Dvar"),"SetDvarString")
                    if type(setter)~="function" then error("Dvar.SetDvarString unavailable") end
                    WF.seq=WF.seq+1
                    local packet=tostring(WF.seq*100+index)
                    setter(HD("pr_wf_click"),packet)
                    WF.lastIndex=index
                    WF.status=(read("pr_wf_click")==packet) and "CLICK "..index.." #"..WF.seq.." SENT" or "DVAR WRITE NOT CONFIRMED"
                end)
                if not ok then WF.status="DVAR WRITE FAILED" end
            end
        end
        return original(...)
    end
    for _,key in ipairs({"NotifyServer",H("NotifyServer")}) do
        local ok,value=pcall(function() return engine[key] end)
        if ok and value==original then
            local assigned=pcall(function() engine[key]=wrapped end)
            if assigned then
                local verified,result=pcall(function() return engine[key] end)
                if verified and result==wrapped then WF.installed=true end
            end
        end
    end
    WF.status=WF.installed and "HOOK OK" or "HOOK FAILED"
end

local function build(parent)
    clear()
    local frame=newElement("UIElement")
    call(frame,"SetAlpha",0);call(frame,"setPriority",1000);passive(frame);call(parent,"addElement",frame)

    call(frame,"SetAnchorsAndPosition",.5,.5,.5,.5,PR_LEFT,PR_LEFT+PR_WIDTH,PR_TOP,PR_TOP+PR_SIZE+8)
    local text=newElement("UIStyledText")
    call(text,"SetAnchorsAndPosition",0,1,0,1,0,PR_WIDTH,0,PR_SIZE+6)
    local fonts=rawget(_G,"FONT_HANDLE")
    local font=get(fonts,"SecondaryRegular") or get(fonts,"TertiaryMedium") or get(fonts,"PrimaryRegular")
    if font then call(text,"SetFont",font) end
    call(text,"SetFontSize",PR_SIZE*(tonumber(rawget(_G,"_PT")) or 1))
    call(text,"SetRGB",PR_RGB);call(text,"SetAlignment",0)
    passive(text);call(frame,"addElement",text)
    S.frame=frame;S.parent=parent;S.text=text
end

local function tick()
    S.ticks=S.ticks+1
    pcall(installWunderfizz)

    if not inMatch() then
        S.removeSeq=nil;S.wfClicked=false;S.wfTreeOpen=nil;S.wfTreeParent=nil
        clearWf();S.wfTreeScan=nil;S.wfTreeTitle=nil;S.wfTreeMenu=nil
        WF.lastIndex=nil

        if S.frame then clear() end
        return
    end

    if S.ticks%30==1 then
        local set=get(rawget(_G,"Dvar"),"SetDvarString")
        if type(set)=="function" and read("pr_lua")~="1" then pcall(set,HD("pr_lua"),"1") end
    end
    pcall(updateRemoveSound)
    local value=read("pr_prompt") or ""
    if invoke(get(rawget(_G,"LUI"),"FlowManager"),"IsInStack",H("MPPauseMenu"))==true then
        hide();hideWf();S.wfClicked=false;S.wfTreeScan=nil;S.wfTreeTitle=nil;S.wfTreeMenu=nil;return
    end
    local parent=displayParent()
    if not parent then hide();hideWf();return end
    if read("pr_wf_near")~="1" then S.wfClicked=false;S.wfTreeOpen=nil end
    local ok,wfOpen=pcall(updateWf,parent)
    if not ok then hideWf();wfOpen=false end

    if wfOpen then hide();return end
    local amount=value:match("^PR_REMOVE:(%d+)$")
    if amount then
        if not S.language or S.ticks%120==1 then S.language=localLanguage() end
        value=(translations[S.language] or translations.en).." (+"..amount..")"
    end
    if value=="" then hide();return end
    if not S.frame or S.parent~=parent then build(parent) end
    if value~=S.last then call(S.text,"setText",value);S.last=value end
    if not S.visible then call(S.frame,"SetAlpha",1,0);S.visible=true end
end

local function timerRoot()
    local L=rawget(_G,"LUI")
    local ok,current=pcall(invoke,L,"GetRoot")
    if ok and current then return current end
    return get(L,"primaryRoot")
end
local function ensureTimer()
    if not S.enabled then return end
    local root=timerRoot()
    if not root then return end
    local okParent,parent=pcall(call,S.timer,"getParent")
    if okParent and parent==root then return end
    if S.timer then pcall(call,S.timer,"closeTree") end
    S.timer=nil
    pcall(function()
        local host=newElement("UIElement")
        passive(host);call(root,"addElement",host);S.timer=host
        local function schedule()
            if not S.enabled or S.timer~=host then return end
            local animation=call(host,"Wait",16)
            if not animation then S.timer=nil;return end
            animation.onComplete=function()
                if not S.enabled or S.timer~=host then return end
                local ok,err=pcall(tick)
                if not ok then
                    if err~=S.lastTickError then
                        S.lastTickError=err
                    end
                    clear();hideWf()
                end
                pcall(schedule)
            end
        end
        schedule()
    end)
end
S.ensureTimer=ensureTimer;S.clear=function() clear();clearWf() end

local installed=setmetatable({},{__mode="k"})
local function install()
    local input=get(rawget(_G,"LUI"),"UIRoot")
    local original=get(input,"QueueInput")
    if type(original)~="function" or installed[input] then return end
    local wrapped=function(...)
        if S.enabled then pcall(ensureTimer) end
        return original(...)
    end
    installed[input]=true
    input.QueueInput=wrapped;input[H("QueueInput")]=wrapped
end
pcall(ensureTimer)
pcall(install)
