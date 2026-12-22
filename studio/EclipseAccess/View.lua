-- Touch, mouse and gamepad share the same Activated controls.
local View={}
local rgb=Color3.fromRGB
local PAL={
    PANEL=rgb(23,23,23), CARD=rgb(30,30,30), ELEVATED=rgb(43,43,43), TEXT=rgb(244,244,244),
    DIM=rgb(190,190,196), ACCENT=rgb(179,234,205), DARK=rgb(18,39,31), WARN=rgb(255,189,142),
}
local function make(class,parent,props)
    local obj=Instance.new(class)
    for k,v in pairs(props) do obj[k]=v end
    obj.Parent=parent
    return obj
end
local function rounded(obj,r)
    make("UICorner",obj,{CornerRadius=UDim.new(0,r or 8)})
    return obj
end
local function block(parent,size,pos,color)
    return make("Frame",parent,{Size=size,Position=pos or UDim2.new(),BorderSizePixel=0,
        BackgroundColor3=color or PAL.PANEL,BackgroundTransparency=color and 0 or 1})
end
local function label(parent,value,size,pos,fontSize,color)
    return make("TextLabel",parent,{Size=size,Position=pos or UDim2.new(),Text=value,TextColor3=color or PAL.TEXT,
        TextSize=fontSize or 15,Font=Enum.Font.GothamMedium,BackgroundTransparency=1,
        TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true})
end
local function button(parent,title,size,pos,fn,on)
    local obj=rounded(make("TextButton",parent,{Size=size,Position=pos or UDim2.new(),
        Text=title,TextColor3=on and PAL.DARK or PAL.TEXT,TextSize=14,Font=Enum.Font.GothamMedium,
        BackgroundColor3=on and PAL.ACCENT or PAL.ELEVATED,BorderSizePixel=0,TextWrapped=true}))
    obj.Activated:Connect(fn)
    return obj
end
local function stack(parent,gap)
    return make("UIListLayout",parent,{SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,gap)})
end
local function wipe(parent)
    for _,item in ipairs(parent:GetChildren()) do
        if item:IsA("GuiObject") then item:Destroy() end
    end
end
local function row(parent,items)
    local box=block(parent,UDim2.new(1,0,0,42))
    local count=#items
    for i,item in ipairs(items) do
        button(box,item[1],UDim2.new(1/count,-6,1,0),UDim2.new((i-1)/count,3,0,0),item[2],item[3])
    end
    return box
end
function View.new(gui,s,nav,micToggle)
    local view={}
    local panel=rounded(block(gui,UDim2.new(1,-20,1,-78),UDim2.new(0.5,0,0.5,-28),PAL.PANEL),14)
    panel.AnchorPoint=Vector2.new(0.5,0.5)
    make("UISizeConstraint",panel,{MaxSize=Vector2.new(560,600)})
    make("UIStroke",panel,{Thickness=1,Color=rgb(68,68,70)})
    label(panel,"ECLIPSE",UDim2.new(0,114,0,42),UDim2.fromOffset(16,0),18,PAL.ACCENT)
    local status=label(panel,"",UDim2.new(1,-138,0,42),UDim2.fromOffset(122,0),13,PAL.TEXT)
    status.TextXAlignment=Enum.TextXAlignment.Right
    local tabs=block(panel,UDim2.new(1,-18,0,42),UDim2.fromOffset(9,42))
    local scroll=make("ScrollingFrame",panel,{Size=UDim2.new(1,-20,1,-105),Position=UDim2.fromOffset(12,96),
        BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=4,CanvasSize=UDim2.new(),
        AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y})
    local body=block(scroll,UDim2.new(1,-8,0,0))
    body.AutomaticSize=Enum.AutomaticSize.Y
    stack(body,9)

    local bar=rounded(block(gui,UDim2.new(1,-20,0,52),UDim2.new(0.5,0,1,-6),PAL.PANEL),12)
    bar.AnchorPoint=Vector2.new(0.5,1)
    make("UISizeConstraint",bar,{MaxSize=Vector2.new(560,52)})
    local toggle=button(bar,"Hide",UDim2.new(0.27,-6,1,-10),UDim2.fromOffset(5,5),function() nav(nil) end)
    local mic=button(bar,"Start mic",UDim2.new(0.42,-6,1,-10),UDim2.new(0.27,2,0,5),micToggle)
    local clock=label(bar,"",UDim2.new(0.31,-8,1,0),UDim2.new(0.69,2,0,0),13)
    clock.TextXAlignment=Enum.TextXAlignment.Center

    local caption=rounded(label(gui,"",UDim2.new(1,-28,0,40),UDim2.new(0.5,0,0,6),20),10)
    caption.AnchorPoint=Vector2.new(0.5,0)
    caption.TextXAlignment=Enum.TextXAlignment.Center
    caption.BackgroundTransparency=0.06
    caption.AutomaticSize=Enum.AutomaticSize.Y
    make("UISizeConstraint",caption,{MaxSize=Vector2.new(750,200)})
    make("UIPadding",caption,{PaddingTop=UDim.new(0,8),PaddingBottom=UDim.new(0,8),
        PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10)})
    local oldPage
    local monitor,notes,queueBox
    local lastQueue
    function view.begin()
        local changed=oldPage~=s.page
        oldPage=s.page
        monitor=nil; notes=nil; queueBox=nil; lastQueue=nil
        wipe(tabs); wipe(body)
        local list={}
        for _,p in ipairs({"Voice","Access","Speak","Social","Settings"}) do
            table.insert(list,{p,function() nav(p) end,s.page==p})
        end
        row(tabs,list)
        if changed then scroll.CanvasPosition=Vector2.zero end
    end
    function view.top() scroll.CanvasPosition=Vector2.zero end
    function view.heading(value)
        local l=label(body,value,UDim2.new(1,0,0,26),nil,17,PAL.ACCENT)
        l.Font=Enum.Font.GothamBold
        l.AutomaticSize=Enum.AutomaticSize.Y
    end
    function view.info(value)
        local l=label(body,value,UDim2.new(1,-4,0,20),nil,14,PAL.DIM)
        l.AutomaticSize=Enum.AutomaticSize.Y
        return l
    end
    function view.buttons(items) return row(body,items) end
    function view.field(key,hint,max,multiline)
        local isNote=key=="scratch"
        local obj=rounded(make("TextBox",body,{Size=UDim2.new(1,0,0,multiline and 108 or 44),
            Text=isNote and s.scratch or s.drafts[key] or "",BackgroundColor3=PAL.CARD,BorderSizePixel=0,
            Font=Enum.Font.Gotham,TextSize=16,TextColor3=PAL.TEXT,PlaceholderText=hint,
            PlaceholderColor3=PAL.DIM,ClearTextOnFocus=false,MultiLine=multiline==true,TextWrapped=multiline==true,
            TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=multiline and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center}))
        make("UIPadding",obj,{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10),
            PaddingTop=UDim.new(0,6),PaddingBottom=UDim.new(0,6)})
        obj:GetPropertyChangedSignal("Text"):Connect(function()
            local text=obj.Text
            if not utf8.len(text) then return end
            local endAt=utf8.offset(text,max+1)
            if endAt then text=string.sub(text,1,endAt-1); obj.Text=text end
            if isNote then s.scratch=text else s.drafts[key]=text end
        end)
        if isNote then notes=obj end
        return obj
    end
    function view.monitor() monitor=view.info("") end
    function view.queue()
        queueBox=block(body,UDim2.new(1,0,0,0))
        queueBox.AutomaticSize=Enum.AutomaticSize.Y
        stack(queueBox,6)
    end
    function view.update(now,words,cancel)
        panel.Visible=s.visible
        status.Text=s.status
        toggle.Text=s.visible and "Hide" or "Eclipse"
        mic.BackgroundColor3=s.listening and PAL.WARN or PAL.ACCENT
        mic.TextColor3=PAL.DARK
        mic.Text=s.listening and (s.mic.." • Stop") or "Start mic"
        if s.deadline then
            local left=math.max(0,math.ceil(s.deadline-now))
            clock.Text=string.format("%02d:%02d",math.floor(left/60),left%60)
        elseif s.status=="Time is up" then clock.Text=s.status
        else clock.Text=s.dictating and "Dictation" or tostring(words).." wpm" end
        caption.Visible=s.captions and s.caption~=""
        caption.Text=s.caption
        caption.TextSize=s.size
        caption.BackgroundColor3=s.contrast and rgb(0,0,0) or PAL.CARD
        caption.TextColor3=s.contrast and rgb(255,244,150) or PAL.TEXT
        local offset=caption.Visible and math.min(gui.AbsoluteSize.Y*0.28,caption.AbsoluteSize.Y+10) or 0
        panel.Size=UDim2.new(1,-20,1,-78-offset)
        panel.Position=UDim2.new(0.5,0,0.5,-28+offset/2)
        if monitor then
            monitor.Text=string.format("Mic  ·  %s      %d words in the last minute",s.mic,words)
        end
        if notes and notes.Text~=s.scratch then notes.Text=s.scratch end
        if queueBox then
            local keys={}
            for _,item in ipairs(s.queue) do table.insert(keys,tostring(item.id)) end
            local key=table.concat(keys,",")
            if lastQueue~=key then
                lastQueue=key
                wipe(queueBox)
                if #s.queue==0 then label(queueBox,"Queue empty",UDim2.new(1,0,0,24),nil,14,PAL.DIM) end
                for i,item in ipairs(s.queue) do
                    local b=block(queueBox,UDim2.new(1,0,0,42))
                    local line=label(b,tostring(i).."   "..item.text,UDim2.new(1,-94,1,0),nil,14)
                    line.TextWrapped=false; line.TextTruncate=Enum.TextTruncate.AtEnd
                    button(b,"Cancel",UDim2.fromOffset(84,40),UDim2.new(1,-84,0,0),function() cancel(item.id) end)
                end
            end
        end
    end
    return view
end
return View
