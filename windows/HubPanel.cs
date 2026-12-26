using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Windows.Forms;

internal sealed partial class Hub
{
    sealed class ToolState { internal bool Active, Installed; internal string Summary; }
    readonly Dictionary<string,ToolState> states = new Dictionary<string,ToolState>();
    readonly Dictionary<string,CheckBox> logins = new Dictionary<string,CheckBox>();
    static readonly Color Soft = Color.FromArgb(52,54,62);
    bool manageLogin;

    static void DrawGrid(Graphics g,int x,int y,int size,Color color)
    {
        float cell = size * .375f, gap = size * .50f;
        using (var ink = new Pen(color,Math.Max(1.45f,size*.095f)))
        {
            for (int i=0;i<4;i++)
                using (var shape = TrayPanel.Round(x+size*.0625f+i%2*gap,y+size*.0625f+i/2*gap,
                    cell,cell,size*.105f)) g.DrawPath(ink,shape);
        }
    }
    static Icon GridIcon()
    {
        return StatusIcon.Create((g,n) => DrawGrid(g,0,0,n,StatusIcon.Foreground));
    }
    void StartResidents()
    {
        foreach (var app in ResidentApps)
            if (File.Exists(Exe(app[0])) && !ToolBridge.Running(app[0])) Launch(app[0],"tray");
    }

    void PaintTray(TrayPanel p)
    {
        if (p.Preview) { PaintPreview(p); return; }
        if (manageLogin) { PaintLogin(p); return; }
        int count = states.Values.Count(t => t.Active);
        DrawGrid(p.G,18,18,18,TrayPanel.Accent);
        p.Text("ToolHub",45,11,78,32,17,TrayPanel.Ink,true);
        p.Box(122,16,76,23,11,Color.FromArgb(29,TrayPanel.Accent));
        p.Text(count + "/" + Apps.Length + " 运行",122,16,76,23,11,TrayPanel.Accent,true,1);
        p.Button("启动常驻",216,13,72,29,StartResidents,false);
        ActionIcon(p,291,12,"\uE72C","刷新状态",UpdateAll,false);
        ActionIcon(p,323,12,"\uE7E8","退出 ToolHub",ToolBridge.Quit,true);
        p.Rule(16,54,332);

        int y = 62;
        // Keep the Mac ordering, but bring active tools and live data to the top.
        foreach (var item in Apps.OrderByDescending(a => states[a[0]].Active))
        {
            PaintTool(p,item,y);
            y += 46;
        }
        p.Rule(16,y+7,332);
        y += 16;
        Action toggle = () => merge.Checked = !merge.Checked;
        if (p.Hit("合并子工具图标",12,y,127,33,toggle,false))
            p.Box(12,y,127,33,8,TrayPanel.Surface);
        Switch(p,17,y+8,merge.Checked);
        p.Text("合并托盘图标",56,y,86,33,12,TrayPanel.Ink);
        p.Button("开机自启",155,y,90,33,() => manageLogin = true,false);
        p.Button("管理工具",253,y,97,33,ToolBridge.Show);
        p.Finish(y+46);
    }
    static void ActionIcon(TrayPanel p,int x,int y,string glyph,string label,Action action,bool dismiss)
    {
        bool hot = p.Hit(label,x,y,31,31,action,dismiss);
        if (hot) p.Box(x,y,31,31,9,TrayPanel.Hover);
        p.Symbol(glyph,x,y,31,hot ? TrayPanel.Ink : TrayPanel.Muted);
    }
    static void Switch(TrayPanel p,int x,int y,bool on)
    {
        p.Box(x,y,32,18,9,on ? Color.FromArgb(44,139,244) : Color.FromArgb(79,81,91));
        p.Box(x+(on ? 16 : 2),y+2,14,14,7,Color.White);
    }
    void PaintTool(TrayPanel p,string[] item,int y)
    {
        string name = item[0];
        var state = states[name];
        string subtitle = state.Active ? String.IsNullOrWhiteSpace(state.Summary) ? "运行中" : state.Summary :
            state.Installed ? item[1] : "未安装";
        int actions = 0;
        for (int j=2; j<item.Length; j+=2) actions += item[j].Length*12+21;
        int left = 330-actions;
        bool hot = state.Installed && p.Hit("打开 " + name,10,y,left-12,44,() => Launch(name,null));
        if (hot || state.Active)
            p.Box(10,y,344,44,10,hot ? TrayPanel.Hover : TrayPanel.Surface);

        ToolGlyph.Draw(p.G,name,18,y+7,30);
        p.Text(name,58,y+2,left-58,21,14,state.Installed ? TrayPanel.Ink : TrayPanel.Muted,true);
        p.Text(subtitle,58,y+22,left-58,18,11,state.Active ? TrayPanel.Green : TrayPanel.Muted);

        if (!state.Installed) return;
        for (int j=2; j<item.Length; j+=2)
        {
            string key = item[j], cmd = item[j+1];
            int w = key.Length*12+16;
            bool over = p.Hit(name+" "+key,left,y+7,w,30,() => Launch(name,cmd));
            p.Box(left,y+9,w,26,7,over ? Color.FromArgb(66,94,129) : state.Active ? TrayPanel.Line : Soft);
            p.Text(key,left,y+9,w,26,12,over ? TrayPanel.Ink : TrayPanel.Accent,false,1);
            left += w+5;
        }
        if (p.Hit(name+" 主窗口",330,y+5,23,34,() => Launch(name,"show")))
            p.Box(330,y+8,23,28,7,TrayPanel.Hover);
        p.Symbol("\uE76C",333,y+14,16,TrayPanel.Muted);
    }
    void PaintPreview(TrayPanel p)
    {
        var running = Apps.Where(a => states[a[0]].Active).ToArray();
        DrawGrid(p.G,17,17,17,TrayPanel.Accent);
        p.Text("ToolHub",43,10,100,30,16,TrayPanel.Ink,true);
        p.Text(running.Length+" 个运行中",148,10,143,30,12,TrayPanel.Muted,false,2);
        int y = 47;
        p.Rule(17,y,274); y += 10;
        if (running.Length == 0)
        {
            p.Text("已安装 "+states.Values.Count(t=>t.Installed)+" 个工具",17,y,274,27,13,TrayPanel.Ink);
            y += 33;
        }
        foreach (var item in running.Take(5))
        {
            string name = item[0];
            ToolGlyph.Draw(p.G,name,17,y+5,29);
            p.Text(name,56,y,224,20,14,TrayPanel.Ink,true);
            string summary = states[name].Summary;
            p.Text(String.IsNullOrWhiteSpace(summary) ? item[1] : summary,56,y+20,232,18,12,TrayPanel.Muted);
            p.Box(282,y+7,7,7,4,TrayPanel.Green);
            y += 44;
        }
        if (running.Length > 5)
        {
            p.Text("另有 "+(running.Length-5)+" 个工具运行中",17,y,274,22,12,TrayPanel.Muted);
            y += 26;
        }
        p.Rule(17,y+4,274);
        p.Text("单击打开工具面板",17,y+10,260,26,12,TrayPanel.Muted);
        p.Symbol("\uE76C",275,y+15,16,TrayPanel.Muted);
        p.Finish(y+44);
    }
    void PaintLogin(TrayPanel p)
    {
        ActionIcon(p,11,12,"\uE72B","返回",() => manageLogin = false,false);
        p.Text("开机自启",50,12,160,31,15,TrayPanel.Ink,true);
        p.Text(logins.Values.Count(b=>b.Checked)+" 个已开启",215,12,132,31,12,TrayPanel.Muted,false,2);
        p.Rule(16,54,332);
        int y = 62;
        foreach (string name in new[] {"ToolHub"}.Concat(Apps.Select(a=>a[0])))
        {
            var box = logins[name];
            if (box.Enabled && p.Hit(name+" 开机自启",10,y,344,41,() => SetLogin(name,!box.Checked),false))
                p.Box(10,y,344,41,10,TrayPanel.Surface);
            if (name == "ToolHub") DrawGrid(p.G,22,y+10,20,TrayPanel.Accent);
            else ToolGlyph.Draw(p.G,name,19,y+7,26);
            p.Text(name,56,y,218,40,14,box.Enabled ? TrayPanel.Ink : TrayPanel.Muted,true);
            if (box.Enabled) Switch(p,310,y+11,box.Checked);
            else p.Text("未安装",285,y,57,40,12,TrayPanel.Muted,false,2);
            y += 41;
        }
        p.Finish(y+10);
    }
}
