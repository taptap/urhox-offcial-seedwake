-- A pilot follows the last lightkeeper's log to reopen the strait.
local J={}
J.title="守灯"
J.wordmark="KEEP THE LIGHT"
J.acts={"望船岬","海底旧站","山腹铸厂","百灯亮起"}
J.roman={"I","II","III","IV"}

-- One source for the field guide, unlock notices and gameplay multipliers.
---@class VoyageAchievement
---@field key string
---@field name string
---@field task string
---@field goal integer
---@field count fun(g:ArkSession):integer
---@field stat string
---@field percent integer
---@field reward string
---@type VoyageAchievement[]
J.achievements={
    {key="sketch",name="初识伙伴",task="写生机械兽",goal=1,count=function(g) return g.focus.count end,
        stat="写生速度",percent=25},
    {key="sprint",name="风的伙伴",task="点亮雾钟",goal=2,count=function(g) return g.homeward.count-1 end,
        stat="徒步冲刺速度",percent=10},
    {key="gather",name="初识花语",task="收集野花",goal=3,count=function(g) return g.flowers.count end,
        stat="野花采集半径",percent=25},
    {key="swim",name="海底拾光",task="拾取珊瑚光",goal=3,count=function(g) return #g.dial.corals end,
        stat="潜泳水平速度",percent=10},
}
J.awardDuration=3.6
for _,a in ipairs(J.achievements) do
    a.reward=a.stat.." +"..a.percent.."%"
end

J.quests={
    {"白穗测风","沿白色草浪测风","爸的红帆还在雾里。得去看看灯塔。"},
    {"红帆","到巡灯架取引缆弓","帆鹿被缆绳绊住了。爸的弓还在白穗边。"},
    {"双帆回转","迎向帆鹿，按 E 上鞍","鞍边的伞架空了。帆鹿，你知道妈把巡灯伞带去哪儿了吗？"},
    {"风从海上来","骑乘穿过草甸，驰上断桥","点亮桥灯，雾里的小艇就能跟上红帆。"},
    {"乘风开闸","射亮两侧风灯","响钳在敲闸。左帆、右帆，都要吃到风。"},
    {"落潮之前","从断桥尽头入海","穹顶下有光。跟着它潜下去。"},
    {"海底来信","西站借泡，东站借光","银鱼给我们让了路。先去哪一边呢？"},
    {"沉没的灯室","游向展厅，寻找两排金灯","那是妈最后一班岗的航图。旧航线正对着桥墩。"},
    {"取回灯火","射亮两侧展柜，靠近铜环取芯","两盏金灯都接通，才能看清妈画的新航道。"},
    {"海底暗河","从巨屏侧边绕过，朝蓝灯标出的海蚀洞游去","是妈的伞盾剑。她把灯芯和这套装备都留给了我。"},
    {"穿过岩隙","游过三座潮汐泵，在出口停一拍","看，下一群已经在等我们了。"},
    {"山腹泵站","射亮压力灯后退圈，再给两舷供水","哪边的信先到，哪边就先来水。先去主阀。"},
    {"接通主轴","前往主轴下的灯座，嵌入灯芯","它把主轴转向了新航道。轮到我接上灯芯了。"},
    {"升灯","走上中央圆台升向天井","妈，这次换我守夜。"},
    {"风雨止息","升至塔顶，射亮新航道的首灯","爸，等我最后一箭。"},
    {J.title,"按 E 闪灯回应，或留下看星空","红帆转过来了！爸，看这边。"}
}
-- Show one achievable action, in the same order that the journey tests it.
J.help={
    "走进白穗间，观察草浪的方向", "右键瞄准铜环，按住左键再松开", "按住右键观察帆鹿，可完成写生",
    "按住 Shift 疾驰点灯，也可慢行过桥", "留在鞍上，射亮左右风灯", "入水后按住 Shift 下潜",
    "西边停一拍，东边穿过鱼群", "空格上浮，Shift 下潜", "两列光汇合，游近灯芯即可取走",
    "跟鱼群停一拍，再划水就能借力", "空格也能随时上浮", "西舷举盾，东舷挥剑斩断缠索",
    "灯座在旋转光环下方", "站到圆台中央"
}
return J
