using Microsoft.Win32;
using System;
using System.IO;
using System.Diagnostics;
using System.Windows.Forms;
using System.Drawing;
using System.Linq;
using System.Collections.Generic;

internal sealed partial class Hub : Form
{
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    static readonly string[][] ResidentApps = {
        new[] {"SwiftDown","多线程下载","暂停","pause","继续","resume"},
        new[] {"SmoothDisplay","分辨率与刷新率","刷新","refresh"},
        new[] {"QuickSnip","截图与贴图","截图","capture","贴图","pin"},
        new[] {"SwiftLogi","罗技设备","刷新","refresh"},
        new[] {"SwiftGlint","中英查词","查剪贴板","lookup","候选窗","hud"}
    };
    static readonly string[][] Apps = ResidentApps.Concat(new[] {
        new[] {"SwiftTick","任务管理","新任务","add"},
        new[] {"SwiftSync","单向镜像","预览","preview"},
        new[] {"SwiftTune","音乐播放器","播放 / 停","playpause","下一首","next"},
        new[] {"SwiftHUD","用量与额度","统计","stats","悬浮窗","togglehud"}
    }).ToArray();
    static string Exe(string name)
    {
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", name, name + ".exe");
    }
    static string LoginCommand(string name) { return "\"" + Exe(name) + "\" --tray"; }
    readonly List<Action> updates = new List<Action>();
    readonly Label count = new Label { Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleLeft };
    readonly Timer timer = new Timer { Interval = 1800 };
    readonly ToolTip help = new ToolTip();
    CheckBox merge;
    static DeskButton ControlButton(string title, EventHandler click)
    {
        var b = new DeskButton { Text=title, Width=80, Height=31 };
        b.Click += click;
        return b;
    }
    static void Launch(string name, string command)
    {
        try
        {
            if (ToolBridge.Smoke) return;
            var exe = Exe(name);
            if (!File.Exists(exe)) throw new FileNotFoundException("未找到 " + exe);
            Process.Start(new ProcessStartInfo(exe,command == null ? "" : "--" + command) {
                UseShellExecute = false, WorkingDirectory = Path.GetDirectoryName(exe)
            }).Dispose();
        }
        catch (Exception ex) { MessageBox.Show(ex.Message, name); }
    }

    static bool Login(string name)
    {
        using (var k = Registry.CurrentUser.OpenSubKey(RunKey))
            return k != null && (string)k.GetValue("PersonalTools." + name) == LoginCommand(name);
    }
    CheckBox LoginBox(string name)
    {
        var box = new DeskSwitch { AccessibleName = name+" 开机自启", Checked = Login(name),
            Enabled = File.Exists(Exe(name)), Width=40 };
        logins[name] = box;
        box.Click += (s,e) => SetLogin(name,box.Checked);
        help.SetToolTip(box, "登录 Windows 时在托盘启动 " + name);
        updates.Add(() => { box.Enabled = File.Exists(Exe(name)); box.Checked = Login(name); });
        return box;
    }
    void SetLogin(string name,bool enabled)
    {
        if (ToolBridge.Smoke || !logins[name].Enabled) return;
        try
        {
            using (var key = Registry.CurrentUser.CreateSubKey(RunKey))
            {
                if (enabled) key.SetValue("PersonalTools." + name, LoginCommand(name));
                else key.DeleteValue("PersonalTools." + name, false);
            }
        }
        catch (Exception ex) { MessageBox.Show(ex.Message, name); }
        logins[name].Checked = Login(name);
    }
    sealed class ToolTitle : Button
    {
        internal string NameText, Summary;
        internal bool Active;
        bool over;
        internal ToolTitle(string name)
        {
            NameText=name; AccessibleName="打开 "+name; Dock=DockStyle.Fill;
            FlatStyle=FlatStyle.Flat; FlatAppearance.BorderSize=0; Cursor=Cursors.Hand; DoubleBuffered=true;
        }
        protected override void OnMouseEnter(EventArgs e) { over=true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { over=false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g=e.Graphics;
            g.Clear(Parent.BackColor);
            float scale=g.DpiX/96f;
            g.ScaleTransform(scale,scale);
            g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
            int w=(int)(Width/scale), h=(int)(Height/scale);
            if(over || (Focused && ShowFocusCues)) Desk.Box(g,0,3,w-3,h-6,9,TrayPanel.Hover);
            ToolGlyph.Draw(g,NameText,9,(h-34)/2,34);
            Desk.Text(g,NameText,55,1,w-62,h/2+1,14,Enabled ? Desk.Ink : Desk.Muted,true);
            Desk.Box(g,56,h/2+8,7,7,4,Active ? Desk.Green : Color.FromArgb(119,122,134));
            Desk.Text(g,Summary,70,h/2,w-78,h/2-3,12,Desk.Muted);
        }
    }

    DeskCard Row(string[] item)
    {
        string name=item[0];
        var row=new DeskCard { Dock=DockStyle.Top, Height=58, Padding=new Padding(5,0,10,3) };
        var title=new ToolTitle(name);
        title.Click+=(s,e)=>Launch(name,"show");
        row.Controls.Add(title);
        var actions=new FlowLayoutPanel { Dock=DockStyle.Right, Width=183, FlowDirection=FlowDirection.RightToLeft, WrapContents=false };
        for(int j=item.Length-2;j>=2;j-=2)
        {
            string cmd=item[j+1];
            var action=ControlButton(item[j],(s,e)=>Launch(name,cmd));
            action.ForeColor=Desk.Accent; action.BackColor=Color.FromArgb(57,62,74);
            action.Margin=new Padding(3,12,3,0);
            actions.Controls.Add(action);
        }
        var stop=ControlButton("\uE7E8",(s,e)=>Launch(name,"quit"));
        stop.Font=new Font("Segoe MDL2 Assets",10);
        stop.ForeColor=Desk.Muted; stop.BackColor=Desk.Card; stop.Width=37;
        stop.AccessibleName="退出 "+name;
        var login=LoginBox(name);
        var switches=new FlowLayoutPanel { Dock=DockStyle.Right,Width=121,WrapContents=false };
        login.Margin=new Padding(23,13,16,0);
        stop.Margin=new Padding(1,12,0,0);
        switches.Controls.AddRange(new Control[]{login,stop});
        row.Controls.Add(actions);
        row.Controls.Add(switches);
        help.SetToolTip(stop,stop.AccessibleName);
        updates.Add(() => {
            bool installed=File.Exists(Exe(name));
            bool active=installed && ToolBridge.Running(name);
            string detail=active ? ToolBridge.ReadStatus(name) : "";
            states[name]=new ToolState { Installed=installed, Active=active, Summary=detail };
            string next=active ? (String.IsNullOrWhiteSpace(detail) ? item[1] : detail) :
                item[1]+(installed ? "   ·   已停止" : "   ·   未安装");
            stop.Enabled=active;
            title.Enabled=actions.Enabled=installed;
            if(title.Summary==next && title.Active==active) return;
            title.Active=active; title.Summary=next;
            title.AccessibleDescription=next;
            help.SetToolTip(title,item[1]+"   ·   "+next);
            title.Invalidate();
        });
        return row;
    }
    void UpdateAll()
    {
        foreach (var update in updates) update();
        if (ToolBridge.Popup != null) ToolBridge.Popup.RefreshContent();
        count.Text = states.Values.Count(t => t.Active) + " 个运行中    /    " +
            states.Values.Count(t => t.Installed) + " 个已安装";
    }

    Hub()
    {
        Text = "ToolHub";
        SuspendLayout();
        Font = new Font("Microsoft YaHei UI",9.75f);
        AutoScaleDimensions = new SizeF(96,96);
        AutoScaleMode = AutoScaleMode.Dpi;
        StartPosition=FormStartPosition.CenterScreen;
        const int rowHeight=59;
        ClientSize=new Size(734,153+rowHeight*Apps.Length);
        MinimumSize=new Size(645,412);
        Padding=new Padding(19,0,19,12);
        var header=new Panel { Dock=DockStyle.Top, Height=93 };
        header.Paint+=(s,e)=>{
            var g=e.Graphics; float scale=g.DpiX/96f;
            g.ScaleTransform(scale,scale);
            int w=(int)(header.Width/scale);
            g.TextRenderingHint=System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
            ToolGlyph.Draw(g,"ToolHub",2,17,40);
            Desk.Text(g,"ToolHub",54,11,190,30,20,Desk.Ink,true);
            Desk.Text(g,"工具与运行状态",14,64,140,26,12,Desk.Muted);
            Desk.Text(g,"快捷操作",w-261,64,90,26,12,Desk.Muted,false,1);
            Desk.Text(g,"登录自启",w-125,64,74,26,12,Desk.Muted,false,1);
            Desk.Text(g,"退出",w-50,64,44,26,12,Desk.Muted,false,1);
        };
        header.Resize+=(s,e)=>header.Invalidate();
        count.Dock=DockStyle.None; count.SetBounds(54,38,289,23); count.ForeColor=Desk.Muted;
        var start=ControlButton("启动常驻工具",(s,e)=>StartResidents());
        start.Primary=true; start.SetBounds(0,0,126,34);
        help.SetToolTip(start,"启动下载、显示器、截图、罗技设备和查词工具");
        var refresh=ControlButton("刷新",(s,e)=>UpdateAll());
        refresh.SetBounds(0,0,64,34);
        var tools=new FlowLayoutPanel {Size=new Size(211,60),Padding=new Padding(2,17,0,0)};
        header.Resize+=(s,e)=>tools.Left=header.Width-tools.Width;
        tools.Controls.AddRange(new Control[]{refresh,start});
        header.Controls.AddRange(new Control[]{count,tools});
        var list=new Panel { Dock=DockStyle.Fill,AutoScroll=true };
        for(int i=Apps.Length-1;i>=0;i--)
        {
            var slot=new Panel { Dock=DockStyle.Top,Height=rowHeight, Padding=new Padding(0,0,0,4) };
            var row=Row(Apps[i]); row.Dock=DockStyle.Fill;
            slot.Controls.Add(row); list.Controls.Add(slot);
        }
        string setting = Path.Combine(ToolBridge.DataDir, "separate-icons");
        ToolBridge.MergeIcons = !File.Exists(setting);
        merge = new DeskSwitch { Text="合并托盘图标", Checked=ToolBridge.MergeIcons, Width=161, Margin=new Padding(5,14,5,0) };
        merge.CheckedChanged += (s,e) => {
            if (merge.Checked) File.Delete(setting);
            else File.WriteAllText(setting,"1");
            ToolBridge.MergeIcons = merge.Checked;
        };
        var login=LoginBox("ToolHub"); login.Text="ToolHub 登录自启"; login.Width=201; login.Margin=new Padding(6,14,0,0);
        var footer=new Panel { Dock=DockStyle.Bottom,Height=48 };
        var settings=new FlowLayoutPanel { Dock=DockStyle.Fill };
        settings.Controls.AddRange(new Control[]{merge,login});
        var exit=ControlButton("退出 ToolHub",(s,e)=>ToolBridge.Quit());
        exit.Dock=DockStyle.Right; exit.Width=112; exit.BackColor=Desk.Bg; exit.ForeColor=Desk.Muted;
        footer.Controls.AddRange(new Control[]{settings,exit});
        Controls.AddRange(new Control[]{list,footer,header});
        Desk.Apply(this);
        ResumeLayout(true);
        Height=Math.Min(Height,Screen.PrimaryScreen.WorkingArea.Height-20);
        ToolBridge.Status = () => count.Text;
        ToolBridge.PaintTray = PaintTray;
        ToolBridge.PanelClosed = () => manageLogin = false;
        ToolBridge.MakeIcon = GridIcon;
        ToolBridge.Action = command => { if (command == "refresh") UpdateAll(); };
        UpdateAll();
        timer.Tick += (s,e) => UpdateAll();
        timer.Start();
        FormClosed += (s,e) => { timer.Dispose(); help.Dispose(); };
    }
    [STAThread] static int Main(string[] args)
    {
        if (args.Contains("--self-test"))
        {
            if (Apps.Select(a => a[0]).Distinct().Count() != Apps.Length) return 1;
            foreach (var a in Apps)
            {
                if (a.Length % 2 != 0 || !Path.IsPathRooted(Exe(a[0])) || !LoginCommand(a[0]).EndsWith(".exe\" --tray")) return 2;
                for (int j=3;j<a.Length;j+=2) if (!ToolBridge.Supports(a[j])) return 3;
            }
            return 0;
        }
        return ToolBridge.Run(args, () => new Hub());
    }
}
