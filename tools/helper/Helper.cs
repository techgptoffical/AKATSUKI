// AKATSUKI desktop helper: the hands and eyes of the Desktop agent. Speaks one JSON object per line over stdin and stdout with the app.
// It never decides anything: the app asks the owner and checks permissions first. Hard limits that hold whatever it is told:
// no typing into password fields, no starting programs by path, only Start-menu apps and https links, deletes go to the Recycle Bin,
// file work stays inside the owner's own folders. It ends when the app does. Built with the C# compiler that ships with Windows.
using System; using System.Collections; using System.Collections.Generic; using System.Diagnostics; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging; using System.IO; using System.IO.Compression; using System.Linq; using System.Runtime.InteropServices; using System.Text; using System.Text.RegularExpressions; using System.Threading; using System.Windows.Automation; using System.Windows.Forms; using System.Speech.Recognition; using System.Web.Script.Serialization;
using Obj = System.Collections.Generic.Dictionary<string, object>;

static class Win {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit)] public struct U { [FieldOffset(0)] public MOUSEINPUT m; [FieldOffset(0)] public KEYBDINPUT k; }
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public U u; }
  [StructLayout(LayoutKind.Sequential)] public struct LL { public POINT p; public uint data, flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Sequential)] public struct LK { public uint vk, scan, flags, time; public IntPtr extra; }
  public delegate bool EnumProc(IntPtr h, IntPtr l); public delegate IntPtr Hook(int c, IntPtr w, IntPtr l);
  [DllImport("user32")] public static extern bool EnumWindows(EnumProc p, IntPtr l); [DllImport("user32")] public static extern bool IsWindowVisible(IntPtr h); [DllImport("user32", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32")] public static extern bool GetWindowRect(IntPtr h, out RECT r); [DllImport("user32")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p); [DllImport("user32")] public static extern IntPtr GetForegroundWindow(); [DllImport("user32")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32")] public static extern bool ShowWindow(IntPtr h, int c); [DllImport("user32")] public static extern bool IsIconic(IntPtr h); [DllImport("user32")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l); [DllImport("user32")] public static extern bool SetCursorPos(int x, int y); [DllImport("user32")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32", SetLastError = true)] public static extern uint SendInput(uint n, INPUT[] i, int s); [DllImport("user32")] public static extern short VkKeyScan(char c); [DllImport("user32")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk); [DllImport("user32")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v); [DllImport("user32")] public static extern bool AttachThreadInput(uint a, uint b, bool on); [DllImport("kernel32")] public static extern uint GetCurrentThreadId();
  [DllImport("user32")] public static extern IntPtr SetWindowsHookEx(int id, Hook h, IntPtr mod, uint t); [DllImport("user32")] public static extern IntPtr CallNextHookEx(IntPtr h, int c, IntPtr w, IntPtr l); [DllImport("kernel32", CharSet = CharSet.Unicode)] public static extern IntPtr GetModuleHandle(string n); [DllImport("user32")] public static extern IntPtr GetShellWindow();
  [DllImport("dwmapi", EntryPoint = "DwmGetWindowAttribute")] public static extern int DwmGetWindowAttribute2(IntPtr h, int a, out RECT v, int s);
  [DllImport("user32")] public static extern IntPtr GetWindow(IntPtr h, uint c); [DllImport("user32")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f); [DllImport("user32")] public static extern IntPtr WindowFromPoint(POINT p); [DllImport("user32")] public static extern IntPtr GetAncestor(IntPtr h, uint f); [DllImport("user32")] public static extern bool BringWindowToTop(IntPtr h); public delegate bool Each(IntPtr h, IntPtr l); [DllImport("user32")] public static extern bool EnumChildWindows(IntPtr h, Each e, IntPtr l);
  [DllImport("dwmapi")] public static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int s);
}

class Cursor2 : Form {                                       // the visible AI cursor: click-through, always on top, never takes focus
  public float cx, cy; public int pulse; public string who = "Agent";
  public Cursor2() { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true; StartPosition = FormStartPosition.Manual; BackColor = Color.Fuchsia; TransparencyKey = Color.Fuchsia; Size = new Size(120, 64); DoubleBuffered = true; }
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override CreateParams CreateParams { get { var p = base.CreateParams; p.ExStyle |= 0x20 | 0x80 | 0x80000 | 0x8 | 0x08000000; return p; } }
  protected override void OnPaint(PaintEventArgs e) {
    var g = e.Graphics; g.SmoothingMode = SmoothingMode.None; var a = new[] { new Point(20, 20), new Point(20, 42), new Point(26, 37), new Point(30, 46), new Point(34, 44), new Point(30, 35), new Point(38, 35) };
    if (pulse > 0) using (var p = new Pen(Color.FromArgb(226, 74, 92), 2)) g.DrawEllipse(p, 20 - (12 - pulse), 20 - (12 - pulse), 2 * (12 - pulse), 2 * (12 - pulse));
    g.FillPolygon(Brushes.Crimson, a); g.DrawPolygon(Pens.White, a);
    using (var f = new Font("Segoe UI", 8.5f, FontStyle.Bold)) { g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.SingleBitPerPixelGridFit; var z = g.MeasureString(who, f); g.FillRectangle(new SolidBrush(Color.FromArgb(24, 25, 31)), 40, 40, z.Width + 6, 18); g.DrawString(who, f, Brushes.White, 43, 41); }
  }
}

static class Program {
  static readonly JavaScriptSerializer J = new JavaScriptSerializer { MaxJsonLength = 64 * 1024 * 1024 }; static readonly object Out = new object(); static Stream so; static volatile bool halt; static volatile bool acting; static long own; static Cursor2 cur; static List<KeyValuePair<string, string>> apps = new List<KeyValuePair<string, string>>(); static readonly ManualResetEvent appsReady = new ManualResetEvent(false);
  static List<AutomationElement> els = new List<AutomationElement>(); static IntPtr target = IntPtr.Zero; static Win.Hook hm, hk; static DateTime lastUser = DateTime.MinValue; static BlockingQueue Q = new BlockingQueue();
  class BlockingQueue { Queue<Obj> q = new Queue<Obj>(); public void Add(Obj o) { lock (q) { q.Enqueue(o); Monitor.Pulse(q); } } public Obj Take() { lock (q) { while (q.Count == 0) Monitor.Wait(q); return q.Dequeue(); } } }
  static void Send(Obj o) { var b = Encoding.UTF8.GetBytes(J.Serialize(o) + "\n"); lock (Out) { try { so.Write(b, 0, b.Length); so.Flush(); } catch { Environment.Exit(0); } } }
  static Obj D(params object[] kv) { var d = new Obj(); for (int i = 0; i < kv.Length; i += 2) d[(string)kv[i]] = kv[i + 1]; return d; }
  static string S(Obj o, string k, string d = "") { object v; return o.TryGetValue(k, out v) && v != null ? v.ToString() : d; }
  static int I(Obj o, string k, int d = 0) { object v; if (!o.TryGetValue(k, out v) || v == null) return d; try { return (int)Math.Round(Convert.ToDouble(v, System.Globalization.CultureInfo.InvariantCulture)); } catch { return d; } }
  static bool B(Obj o, string k) { object v; return o.TryGetValue(k, out v) && v is bool && (bool)v; }
  class Say : Exception { public Say(string m) : base(m) { } }

  [STAThread] static void Main() {
    try { Win.SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }
    so = Console.OpenStandardOutput(); own = Process.GetCurrentProcess().Id; cur = new Cursor2(); var h = cur.Handle;
    var ix = new Thread(Index) { IsBackground = true }; ix.SetApartmentState(ApartmentState.STA); ix.Start();
    new Thread(Read) { IsBackground = true }.Start(); var w = new Thread(Work) { IsBackground = true }; w.SetApartmentState(ApartmentState.STA); w.Start();
    bool hot = Win.RegisterHotKey(h, 1, 0x4000 | 1 | 2, 0x51);          // Ctrl+Alt+Q stops everything, from any program
    Application.AddMessageFilter(new Hot());
    hm = (c, wp, lp) => { int m = (int)wp; if (c >= 0 && !real) { var u = (Win.LL)Marshal.PtrToStructure(lp, typeof(Win.LL)); if ((u.flags & 1) == 0) lastInput = Environment.TickCount; } if (c >= 0 && acting && real && (m == 0x201 || m == 0x204 || m == 0x207 || m == 0x20B || m == 0x20A) && since.ElapsedMilliseconds > 600) { var d = (Win.LL)Marshal.PtrToStructure(lp, typeof(Win.LL)); if ((d.flags & 1) == 0 && !App(d.p)) User(m == 0x20A ? "wheel" : "click"); } return Win.CallNextHookEx(IntPtr.Zero, c, wp, lp); };
    hk = (c, wp, lp) => { if (c >= 0) { var d = (Win.LK)Marshal.PtrToStructure(lp, typeof(Win.LK)); if ((d.flags & 0x10) == 0) { lastInput = Environment.TickCount; if (acting && real && (int)wp == 0x100) User("key"); } } return Win.CallNextHookEx(IntPtr.Zero, c, wp, lp); };
    var mod = Win.GetModuleHandle(null); Win.SetWindowsHookEx(14, hm, mod, 0); Win.SetWindowsHookEx(13, hk, mod, 0);
    Send(D("event", "ready", "hotkey", hot)); Application.Run();
  }
  class Hot : IMessageFilter { public bool PreFilterMessage(ref Message m) { if (m.Msg == 0x312) { halt = true; Send(D("event", "stop")); Hide(); return true; } return false; } }
  static volatile bool real;                                      // the owner's own mouse or keyboard is in use right now: only then does their touch mean "give it back"
  static int lastInput = Environment.TickCount - 60000; static AutomationElement aimed;          // aimed = the field the agent's own cursor is in
  static void Take() {          // borrow the real mouse and keyboard, but never while the owner is using them
    if (target == IntPtr.Zero) throw new Say("Look at the window first");
    bool told = false; try { for (int i = 0; Environment.TickCount - lastInput < 1000; i++) { Check(); if (i == 20) { told = true; Send(D("event", "want", "on", true)); } if (i > 300) throw new Say("The owner is using the mouse and keyboard right now. Use controls by number, or wait and try again"); Thread.Sleep(50); } } finally { if (told) Send(D("event", "want", "on", false)); }
    Check(); real = true; Send(D("event", "real", "on", true)); Aim();
  }
  static uint app;          // the program this helper works for: a click on its own card or window is not taking control back
  static bool App(Win.POINT p) { return app != 0 && Pid(Win.WindowFromPoint(p)) == app; }
  static readonly Stopwatch since = Stopwatch.StartNew();          // since control was given: a second click on Allow is not a wish to stop
  static void User(string by) { if ((DateTime.Now - lastUser).TotalSeconds < 2) return; lastUser = DateTime.Now; halt = true; ThreadPool.QueueUserWorkItem(_ => Send(D("event", "user_input", "by", by, "after_ms", since.ElapsedMilliseconds))); }   // the owner touched mouse or keyboard: hand control back at once
  static void Read() {
    using (var r = new StreamReader(Console.OpenStandardInput(), new UTF8Encoding(false))) { string l; while ((l = r.ReadLine()) != null) { Obj o; try { o = J.Deserialize<Obj>(l); } catch { continue; } if (o == null) continue; var op = S(o, "op"); if (op == "halt") { halt = true; Hide(); Send(D("id", I(o, "id"), "ok", true)); } else if (op.StartsWith("ear_")) { try { Ear(op, o); Send(D("id", I(o, "id"), "ok", true)); } catch (Exception e) { Send(D("id", I(o, "id"), "ok", false, "text", e.Message)); } } else Q.Add(o); } }
    Environment.Exit(0);
  }
  static void Work() { while (true) { var o = Q.Take(); int id = I(o, "id"); try { var r = Do(S(o, "op"), o); r["id"] = id; if (!r.ContainsKey("ok")) r["ok"] = true; Send(r); } catch (Say e) { Send(D("id", id, "ok", false, "text", e.Message)); } catch (Exception e) { Send(D("id", id, "ok", false, "text", e.GetType().Name + ": " + e.Message)); } finally { if (real) { real = false; Send(D("event", "real", "on", false)); } } } }

  static Obj Do(string op, Obj o) {
    switch (op) {
      case "ping": return D("text", "ready");
      case "begin": halt = false; app = (uint)I(o, "app"); lastUser = DateTime.MinValue; since.Restart(); acting = true; cur.who = S(o, "who", "Agent"); return D();
      case "hold": acting = false; return D();                       // a question is open: the owner may click without that counting as taking back control
      case "go": since.Restart(); if (!halt) acting = true; return D();
      case "end": acting = false; aimed = null; Hide(); return D();
      case "apps": appsReady.WaitOne(8000); return D("apps", apps.Select(a => a.Key).ToArray());
      case "open": target = IntPtr.Zero; aimed = null; return Open(S(o, "target"), B(o, "url"));
      case "windows": return D("windows", WinList());
      case "focus": { var w = Find(S(o, "title")); if (w != target) aimed = null; if (!Focus(w)) throw new Say(Title(w) + " could not be brought to the front"); return D("text", "Switched to " + Title(w)); }
      case "close": { var w = Find(S(o, "title")); var t = Title(w); Win.PostMessage(w, 0x10, IntPtr.Zero, IntPtr.Zero); Thread.Sleep(350); return D("text", Win.IsWindowVisible(w) ? t + " is still open. It may be asking about unsaved work." : "Closed " + t); }
      case "minimize": { var w = Find(S(o, "title")); Win.ShowWindow(w, 6); return D("text", "Minimised " + Title(w)); }
      case "maximize": { var w = Find(S(o, "title")); Win.ShowWindow(w, 3); return D("text", "Maximised " + Title(w)); }
      case "look": return Look(o);
      case "shot": { using (var b = Grab()) { b.Save(Mine(S(o, "path")), ImageFormat.Png); } return D("text", "Saved a screenshot to " + S(o, "path"), "path", S(o, "path")); }
      case "click": { string did = B(o, "mouse") || S(o, "button", "left") != "left" ? null : Direct(o); if (did != null) return D("text", did, "own", true); Take(); Point p = At(o); Clear(p); Click(p, S(o, "button", "left"), B(o, "double")); aimed = o.ContainsKey("element") && Field(els[I(o, "element") - 1]) ? els[I(o, "element") - 1] : null; return D("text", "Clicked " + p.X + "," + p.Y + " with the mouse", "own", false); }
      case "reach": Clear(At(o)); return D("text", "Nothing covers it");          // the same check a click makes, without clicking
      case "type": { string into = Put(S(o, "text"), B(o, "replace")); if (into != null) return D("text", into, "own", true); Take(); Into(true); if (B(o, "replace")) Key("ctrl+a"); Type(S(o, "text")); return D("text", "Typed " + S(o, "text").Length + " characters with the keyboard", "own", false); }
      case "key": Take(); Into(false); Key(S(o, "keys")); if (Regex.IsMatch(S(o, "keys"), "(?i)win|alt")) { target = IntPtr.Zero; aimed = null; } return D("text", "Pressed " + S(o, "keys"));
      case "scroll": { if (Roll(I(o, "amount", 3))) return D("text", "Scrolled", "own", true); Take(); if (o.ContainsKey("x") || o.ContainsKey("element")) Glide(At(o)); Mouse(0x800, (uint)(-120 * I(o, "amount", 3))); return D("text", "Scrolled"); }
      case "wait": { int n = Math.Min(I(o, "ms", 500), 5000); for (int i = 0; i < n && !halt; i += 50) Thread.Sleep(50); return D("text", "Waited"); }
      case "files": return Files(o);
      case "read": return D("text", Doc(B(o, "owner") ? Path.GetFullPath(S(o, "path")) : Mine(S(o, "path"))));             // owner = a file the owner attached themselves
      case "hear": return Hear(Mine(S(o, "path")), o.ContainsKey("names") ? o["names"] as Obj : null);
    }
    throw new Say("Unknown action " + op);
  }

  // ---- programs, links and windows
  static void Index() {
    try { dynamic sh = Activator.CreateInstance(System.Type.GetTypeFromProgID("Shell.Application")); dynamic f = sh.NameSpace("shell:AppsFolder"); foreach (dynamic i in f.Items()) { string n = i.Name, p = i.Path; if (!string.IsNullOrEmpty(n) && !Regex.IsMatch(n, "uninstall|help|readme|website", RegexOptions.IgnoreCase)) lock (apps) apps.Add(new KeyValuePair<string, string>(n, p)); } } catch { }
    appsReady.Set();
  }
  static string Norm(string s) { return Regex.Replace(s.ToLowerInvariant(), "[^a-z0-9\\u0900-\\u097f]+", " ").Trim(); }
  static int Score(string name, string q) { name = Norm(name); if (name == q) return 100; if ((" " + name + " ").Contains(" " + q + " ")) return 80 - Math.Min(30, name.Length - q.Length); if (name.StartsWith(q)) return 60 - Math.Min(30, name.Length - q.Length); return name.Replace(" ", "").Contains(q.Replace(" ", "")) && q.Length > 3 ? 40 - Math.Min(30, name.Length - q.Length) : 0; }
  static Obj Open(string t, bool url) {
    var sw = Stopwatch.StartNew();
    if (url) { Uri u; if (!Uri.TryCreate(t, UriKind.Absolute, out u) || u.Scheme != "https") throw new Say("Only https links can be opened"); Process.Start(new ProcessStartInfo(u.AbsoluteUri) { UseShellExecute = true }); return D("text", "Opened " + u.Host, "ms", sw.ElapsedMilliseconds); }
    appsReady.WaitOne(8000); var q = Norm(t); if (q == "") throw new Say("No program named"); var b = apps.Select(a => new { a, s = Score(a.Key, q) }).OrderByDescending(x => x.s).FirstOrDefault(); if (b == null || b.s <= 0) throw new Say("There is no app called “" + t + "” in the Start menu");
    Process.Start(new ProcessStartInfo("explorer.exe", "\"shell:AppsFolder\\" + b.a.Value.Replace("\"", "") + "\"") { UseShellExecute = true }); return D("text", "Opened " + b.a.Key, "name", b.a.Key, "ms", sw.ElapsedMilliseconds);
  }
  static string Title(IntPtr h) { var s = new StringBuilder(300); Win.GetWindowText(h, s, 300); return s.ToString(); }
  static string Proc(IntPtr h) { uint p; Win.GetWindowThreadProcessId(h, out p); try { return Process.GetProcessById((int)p).ProcessName; } catch { return ""; } }
  static List<IntPtr> Tops() { var l = new List<IntPtr>(); Win.EnumWindows((h, _) => { int c = 0; Win.RECT r; if (Win.IsWindowVisible(h) && Title(h) != "" && h != Win.GetShellWindow()) { Win.DwmGetWindowAttribute(h, 14, out c, 4); Win.GetWindowRect(h, out r); uint p; Win.GetWindowThreadProcessId(h, out p); if (c == 0 && p != own && r.R - r.L > 60) l.Add(h); } return true; }, IntPtr.Zero); return l; }
  static object[] WinList() { var f = Win.GetForegroundWindow(); return Tops().Select(h => (object)D("title", Title(h), "app", Proc(h), "active", h == f, "minimised", Win.IsIconic(h))).ToArray(); }
  static IntPtr Find(string q) { if (q == "") return Front(); var n = Norm(q); var b = Tops().Select(h => new { h, s = Math.Max(Score(Title(h), n), Math.Max(Score(Proc(h), n), Norm(Title(h)).Contains(n) ? 35 : 0)) }).Where(x => x.s > 0).OrderByDescending(x => x.s).FirstOrDefault(); if (b == null) throw new Say("No open window matches “" + q + "”"); return b.h; }
  static IntPtr Front() { var f = Win.GetForegroundWindow(); if (f != IntPtr.Zero && Proc(f) != "AKATSUKI" && !Proc(f).StartsWith("Godot")) return f; var l = Tops().Where(h => Proc(h) != "AKATSUKI" && !Proc(h).StartsWith("Godot") && !Win.IsIconic(h)).ToList(); if (l.Count == 0) throw new Say("No other window is open"); return l[0]; }
  static bool Focus(IntPtr w) {
    if (Win.IsIconic(w)) Win.ShowWindow(w, 9); target = w;
    for (int k = 0; k < 3 && !Has(Win.GetForegroundWindow()); k++) {
      if (k > 0) { var i = new Win.INPUT { type = 0 }; Win.SendInput(1, new[] { i }, Marshal.SizeOf(typeof(Win.INPUT))); }          // an empty input event: Windows then lets this program change the front window
      uint p; var a = Win.GetWindowThreadProcessId(Win.GetForegroundWindow(), out p); var me = Win.GetCurrentThreadId(); Win.AttachThreadInput(me, a, true); Win.BringWindowToTop(w); Win.SetForegroundWindow(w); Win.AttachThreadInput(me, a, false); Thread.Sleep(180);
    }
    return Has(Win.GetForegroundWindow());
  }
  static uint Pid(IntPtr h) { uint p; Win.GetWindowThreadProcessId(h, out p); return p; }
  static bool Has(IntPtr h) {          // is this the chosen window, or a dialog or menu of the same program?
    if (h == IntPtr.Zero || target == IntPtr.Zero) return false; if (h == target) return true; var s = new HashSet<uint> { Pid(target) }; Win.EnumChildWindows(target, (c, _) => { s.Add(Pid(c)); return true; }, IntPtr.Zero); return s.Contains(Pid(h)) && Proc(h) != "explorer" && Proc(h) != "ApplicationFrameHost";
  }
  static void Aim() { Check(); if (target == IntPtr.Zero) throw new Say("Look at the window first"); if (!Has(Win.GetForegroundWindow()) && !Focus(target)) throw new Say("That window could not be brought to the front, so nothing was typed or clicked"); }
  static void Clear(Point p) { var h = Win.GetAncestor(Win.WindowFromPoint(new Win.POINT { X = p.X, Y = p.Y }), 2); if (!Has(h)) throw new Say("Another window covers that spot, so nothing was clicked. Move it or use the keyboard"); }

  // ---- seeing
  static Bitmap Shot(IntPtr w, Rectangle q) {
    Win.RECT r; Win.GetWindowRect(w, out r); using (var b = new Bitmap(r.R - r.L, r.B - r.T, PixelFormat.Format24bppRgb)) {
      using (var g = Graphics.FromImage(b)) { var dc = g.GetHdc(); bool ok; try { ok = Win.PrintWindow(w, dc, 2); } finally { g.ReleaseHdc(dc); } if (!ok) throw new Say("That window cannot be read"); }
      return b.Clone(new Rectangle(q.X - r.L, q.Y - r.T, q.Width, q.Height), b.PixelFormat); }
  }
  static Bitmap Grab() { var s = Screen.PrimaryScreen.Bounds; var b = new Bitmap(s.Width, s.Height, PixelFormat.Format24bppRgb); using (var g = Graphics.FromImage(b)) g.CopyFromScreen(s.Location, Point.Empty, s.Size); return b; }
  static Obj Look(Obj o) {
    var w = S(o, "title") != "" ? Find(S(o, "title")) : Mine2(); if (Win.IsIconic(w)) { Win.ShowWindow(w, 4); Thread.Sleep(400); } if (w != target) aimed = null; target = w;          // read where it stands: the owner's window stays in front
    var L = new List<object>(); var said = new List<object>(); els = new List<AutomationElement>(); var sc = Screen.PrimaryScreen.Bounds; var t0 = Stopwatch.StartNew();
    try {
      var c = new CacheRequest(); foreach (var p in new[] { AutomationElement.NameProperty, AutomationElement.ControlTypeProperty, AutomationElement.BoundingRectangleProperty, AutomationElement.IsEnabledProperty, AutomationElement.IsPasswordProperty, AutomationElement.IsKeyboardFocusableProperty, AutomationElement.HasKeyboardFocusProperty, ValuePattern.ValueProperty }) c.Add(p); c.TreeFilter = Automation.ControlViewCondition;
      var want = new[] { ControlType.Button, ControlType.Edit, ControlType.Hyperlink, ControlType.MenuItem, ControlType.TabItem, ControlType.ListItem, ControlType.CheckBox, ControlType.RadioButton, ControlType.ComboBox, ControlType.TreeItem, ControlType.Document, ControlType.SplitButton, ControlType.Slider, ControlType.DataItem, ControlType.Text }; var cond = new OrCondition(want.Select(x => (Condition)new PropertyCondition(AutomationElement.ControlTypeProperty, x)).ToArray());
      AutomationElementCollection all = null; var th = new Thread(() => { try { using (c.Activate()) all = AutomationElement.FromHandle(w).FindAll(TreeScope.Descendants, new AndCondition(cond, new PropertyCondition(AutomationElement.IsOffscreenProperty, false))); } catch { } }) { IsBackground = true }; th.SetApartmentState(ApartmentState.MTA); th.Start(); th.Join(4000);
      if (all != null) foreach (AutomationElement e in all) { var r = e.Cached.BoundingRectangle; if (r.IsEmpty || r.Width < 4 || r.Height < 4 || r.Right < 0 || r.Bottom < 0 || r.X > sc.Width || r.Y > sc.Height || !e.Cached.IsEnabled) continue; var n = (e.Cached.Name ?? "").Replace("\n", " "); var ty = e.Cached.ControlType.ProgrammaticName.Replace("ControlType.", ""); if (n == "" && ty != "Edit" && ty != "Document") continue; if (ty == "Text") { if (said.Count < 80) said.Add(D("t", n.Length > 200 ? n.Substring(0, 200) : n, "x", (int)r.X, "y", (int)r.Y)); continue; } if (els.Count >= 140) break; els.Add(e); L.Add(D("n", els.Count, "type", ty, "name", n.Length > 90 ? n.Substring(0, 90) : n, "x", (int)(r.X + r.Width / 2), "y", (int)(r.Y + r.Height / 2), "focused", e.Cached.HasKeyboardFocus || Same(e), "secret", e.Cached.IsPassword, "value", ty == "Edit" || ty == "ComboBox" ? Held(e) : "")); }
    } catch { }
    var res = D("window", Title(w), "app", Proc(w), "elements", L.ToArray(), "screen", new[] { sc.Width, sc.Height }, "ms", 0);
    Win.RECT wr; if (Win.DwmGetWindowAttribute2(w, 9, out wr, 16) != 0) Win.GetWindowRect(w, out wr); var q0 = Rectangle.Intersect(new Rectangle(wr.L, wr.T, wr.R - wr.L, wr.B - wr.T), sc);
    if (q0.Width > 40 && q0.Height > 40) using (var b = Shot(w, q0)) {          // drawn by the window itself, so nothing that covers it is ever read
      if (B(o, "ocr") || L.Count < 4) res["text"] = said.Concat(((IEnumerable)Ocr(b, q0.Location)).Cast<object>()).ToArray();          // labels as the program states them, then what is only drawn
      if (B(o, "image")) { res["left"] = q0.X; res["top"] = q0.Y; double k = Math.Min(1.0, 1280.0 / b.Width); using (var s = new Bitmap(b, (int)(b.Width * k), (int)(b.Height * k))) using (var m = new MemoryStream()) { var q = new EncoderParameters(1); q.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 72L); s.Save(m, ImageCodecInfo.GetImageEncoders().First(x => x.MimeType == "image/jpeg"), q); res["image"] = Convert.ToBase64String(m.ToArray()); res["scale"] = k; } }
    }
    res["ms"] = t0.ElapsedMilliseconds; return res;
  }
  static T Wait<T>(Windows.Foundation.IAsyncOperation<T> a) { var t = WindowsRuntimeSystemExtensions.AsTask(a); t.Wait(20000); return t.Result; }
  static Windows.Media.Ocr.OcrResult Ocr1(Bitmap b) {
    var e = Windows.Media.Ocr.OcrEngine.TryCreateFromUserProfileLanguages(); if (e == null) return null; int cap = (int)Windows.Media.Ocr.OcrEngine.MaxImageDimension; if (b.Width > cap || b.Height > cap) return null;
    using (var m = new MemoryStream()) { b.Save(m, ImageFormat.Bmp); m.Position = 0; var d = Wait(Windows.Graphics.Imaging.BitmapDecoder.CreateAsync(WindowsRuntimeStreamExtensions.AsRandomAccessStream(m))); return Wait(e.RecognizeAsync(Wait(d.GetSoftwareBitmapAsync()))); }
  }
  static object[] Ocr(Bitmap b, Point at) { try { var r = Ocr1(b); if (r == null) return new object[0]; return r.Lines.Take(160).Select(l => { var q = l.Words[0].BoundingRect; var z = l.Words[l.Words.Count - 1].BoundingRect; return (object)D("t", l.Text, "x", (int)(at.X + (q.X + z.X + z.Width) / 2), "y", (int)(at.Y + q.Y + q.Height / 2)); }).ToArray(); } catch { return new object[0]; } }

  // ---- acting
  static void Hide() { try { cur.BeginInvoke((Action)(() => cur.Hide())); } catch { } }
  static void Check() { if (halt) throw new Say("Stopped"); }
  static Point At(Obj o) { if (o.ContainsKey("element")) { int i = I(o, "element"); if (i < 1 || i > els.Count) throw new Say("There is no element " + i + ". Look again"); var r = els[i - 1].Current.BoundingRectangle; if (r.IsEmpty) throw new Say("That element is gone. Look again"); return new Point((int)(r.X + r.Width / 2), (int)(r.Y + r.Height / 2)); } var s = Screen.PrimaryScreen.Bounds; var p = new Point(I(o, "x", -1), I(o, "y", -1)); if (!s.Contains(p)) throw new Say("That point is off the screen"); return p; }
  static void Glide(Point p) {
    Check(); Win.POINT a; Win.GetCursorPos(out a); int n = Math.Max(6, Math.Min(22, (int)(Math.Sqrt((p.X - a.X) * (double)(p.X - a.X) + (p.Y - a.Y) * (double)(p.Y - a.Y)) / 45)));
    for (int i = 1; i <= n; i++) { Check(); double t = i / (double)n; t = t * t * (3 - 2 * t); int x = (int)(a.X + (p.X - a.X) * t), y = (int)(a.Y + (p.Y - a.Y) * t); Win.SetCursorPos(x, y); int f = i; cur.BeginInvoke((Action)(() => { cur.pulse = 0; cur.Location = new Point(x - 20, y - 20); if (!cur.Visible) cur.Show(); if (f == 1) cur.Invalidate(); })); Thread.Sleep(12); }
  }
  // ---- the agent's own cursor: works a control directly through Windows accessibility. The owner's pointer, focus and keyboard are left alone.
  static IntPtr Mine2() {          // no window named: the one being worked in, or a dialog it has opened, before whatever the owner has in front
    if (target == IntPtr.Zero || !Win.IsWindowVisible(target)) return Front(); var f = Win.GetForegroundWindow(); if (Has(f)) return f; var d = Win.GetWindow(target, 6); return d != IntPtr.Zero && Win.IsWindowVisible(d) ? d : target;
  }
  static string Held(AutomationElement e) { try { if (e.Cached.IsPassword) return ""; var v = e.GetCachedPropertyValue(ValuePattern.ValueProperty, true) as string ?? ""; return v.Length > 300 ? v.Substring(0, 300) + "…" : v; } catch { return ""; } }          // what a field holds, as the program states it
  static void Back(IntPtr was) {          // some programs come forward when a control is pressed: the owner's window goes back in front
    var f = Win.GetForegroundWindow(); if (f == was || was == IntPtr.Zero || !Win.IsWindowVisible(was) || Has(was) || !Has(f)) return; uint p; var a = Win.GetWindowThreadProcessId(f, out p); var i = Win.GetCurrentThreadId(); Win.AttachThreadInput(i, a, true); Win.SetForegroundWindow(was); Win.AttachThreadInput(i, a, false);
  }
  static bool Same(AutomationElement e) { try { return aimed != null && Automation.Compare(e, aimed); } catch { return false; } }
  static ValuePattern Value(AutomationElement e) { object p; try { if (e.TryGetCurrentPattern(ValuePattern.Pattern, out p) && !((ValuePattern)p).Current.IsReadOnly) return (ValuePattern)p; } catch { } return null; }
  static bool Field(AutomationElement e) { try { var t = e.Current.ControlType; return t == ControlType.Edit || t == ControlType.Document || t == ControlType.ComboBox && Value(e) != null; } catch { return false; } }
  static Point me = new Point(-1, -1);
  static void Own(Point p) {
    if (me.X < 0) me = new Point(Screen.PrimaryScreen.Bounds.Width / 2, Screen.PrimaryScreen.Bounds.Height / 2); var a = me; int n = Math.Max(6, Math.Min(22, (int)(Math.Sqrt((p.X - a.X) * (double)(p.X - a.X) + (p.Y - a.Y) * (double)(p.Y - a.Y)) / 45)));
    for (int i = 1; i <= n; i++) { Check(); double t = i / (double)n; t = t * t * (3 - 2 * t); int x = (int)(a.X + (p.X - a.X) * t), y = (int)(a.Y + (p.Y - a.Y) * t); cur.BeginInvoke((Action)(() => { cur.pulse = 0; cur.Location = new Point(x - 20, y - 20); if (!cur.Visible) cur.Show(); cur.Invalidate(); })); Thread.Sleep(12); }
    me = p; cur.BeginInvoke((Action)(() => { cur.pulse = 6; cur.Invalidate(); }));
  }
  static bool Act(Action a) {          // a button that opens a dialog may only answer once the dialog closes, so it is not waited for
    Exception x = null; var t = new Thread(() => { try { a(); } catch (Exception e) { x = e; } }) { IsBackground = true }; t.SetApartmentState(ApartmentState.MTA); t.Start(); bool end = t.Join(2500); if (x is ElementNotAvailableException) throw new Say("That element is gone. Look again"); return !end || x == null;
  }
  static string Direct(Obj o) {          // null = this control cannot be worked this way
    if (!o.ContainsKey("element")) return null; var at = At(o); var e = els[I(o, "element") - 1]; ControlType ty; string n; bool secret; try { ty = e.Current.ControlType; n = e.Current.Name ?? ""; secret = e.Current.IsPassword; if (!e.Current.IsEnabled) throw new Say("That control is switched off"); } catch (ElementNotAvailableException) { throw new Say("That element is gone. Look again"); }
    if (secret) throw new Say("This is a password field. The owner has to type passwords"); bool dbl = B(o, "double"); if (n.Length > 60) n = n.Substring(0, 60);
    if (Field(e)) { if (dbl || Value(e) == null) return null; Own(at); aimed = e; return "The cursor is in “" + n + "”. Type now"; }
    object p; bool item = ty == ControlType.ListItem || ty == ControlType.TreeItem || ty == ControlType.DataItem || ty == ControlType.TabItem || ty == ControlType.RadioButton; Action a = null;
    if (dbl) { if (item && e.TryGetCurrentPattern(InvokePattern.Pattern, out p)) a = ((InvokePattern)p).Invoke; }
    else if (item && e.TryGetCurrentPattern(SelectionItemPattern.Pattern, out p)) a = ((SelectionItemPattern)p).Select;
    else if (e.TryGetCurrentPattern(InvokePattern.Pattern, out p)) a = ((InvokePattern)p).Invoke;
    else if (e.TryGetCurrentPattern(TogglePattern.Pattern, out p)) a = ((TogglePattern)p).Toggle;
    else if (e.TryGetCurrentPattern(ExpandCollapsePattern.Pattern, out p)) { var q = (ExpandCollapsePattern)p; a = q.Current.ExpandCollapseState == ExpandCollapseState.Expanded ? (Action)q.Collapse : q.Expand; }
    if (a == null) return null; Own(at); Check(); var was = Win.GetForegroundWindow(); if (!Act(a)) return null; aimed = null; Thread.Sleep(120); Back(was); return "Pressed “" + n + "”";
  }
  static string Put(string s, bool replace) {          // null = needs the real keyboard
    Check(); if (aimed == null) return null; try { if (aimed.Current.IsPassword) throw new Say("This is a password field. The owner has to type passwords"); } catch (ElementNotAvailableException) { aimed = null; throw new Say("That field is gone. Look again"); }
    if (s.Contains("\n") || s.Contains("\t")) return null; var v = Value(aimed); if (v == null) return null; string old, now; var was = Win.GetForegroundWindow(); try { old = v.Current.Value ?? ""; now = replace ? s : old + s; if (!Act(() => v.SetValue(now))) return null; Thread.Sleep(80); Back(was); if (now != old && (v.Current.Value ?? "") == old) return null; } catch (Say) { throw; } catch { return null; }
    return "Typed " + s.Length + " characters";
  }
  static void Into(bool must) { if (aimed == null) return; try { aimed.SetFocus(); Thread.Sleep(60); } catch { if (must) throw new Say("That field does not take the keyboard. Click it with \"mouse\": true and type again"); } }
  static bool Roll(int by) {
    Check(); if (target == IntPtr.Zero) throw new Say("Look at the window first"); bool moved = false; Act(() => { var c = new AndCondition(new PropertyCondition(AutomationElement.IsScrollPatternAvailableProperty, true), new PropertyCondition(ScrollPattern.VerticallyScrollableProperty, true)); var e = AutomationElement.FromHandle(target).FindFirst(TreeScope.Descendants, c); if (e == null) return; var s = (ScrollPattern)e.GetCurrentPattern(ScrollPattern.Pattern); double was = s.Current.VerticalScrollPercent; for (int i = 0; i < Math.Min(30, Math.Abs(by) * 3); i++) s.ScrollVertical(by > 0 ? ScrollAmount.SmallIncrement : ScrollAmount.SmallDecrement); moved = Math.Abs(s.Current.VerticalScrollPercent - was) > 0.01; }); return moved;
  }
  static void Mouse(uint f, uint data = 0) { Check(); var i = new Win.INPUT { type = 0 }; i.u.m.flags = f; i.u.m.data = data; Win.SendInput(1, new[] { i }, Marshal.SizeOf(typeof(Win.INPUT))); }
  static void Click(Point p, string b, bool dbl) { Glide(p); uint d = b == "right" ? 8u : b == "middle" ? 0x20u : 2u; for (int k = 0; k < (dbl ? 2 : 1); k++) { Mouse(d); Thread.Sleep(30); Mouse(d * 2); Thread.Sleep(50); } cur.BeginInvoke((Action)(() => { cur.pulse = 6; cur.Invalidate(); })); Thread.Sleep(160); }
  static void K(ushort vk, ushort scan, uint f) { var i = new Win.INPUT { type = 1 }; i.u.k.vk = vk; i.u.k.scan = scan; i.u.k.flags = f; Win.SendInput(1, new[] { i }, Marshal.SizeOf(typeof(Win.INPUT))); }
  static void Type(string s) {
    bool secret = false; try { var f = AutomationElement.FocusedElement; secret = f != null && f.Current.IsPassword; } catch { } if (secret) throw new Say("This is a password field. The owner has to type passwords");
    foreach (var c in s.Replace("\r\n", "\n")) { Check(); if (c == '\n') { K(13, 0, 0); K(13, 0, 2); } else if (c == '\t') { K(9, 0, 0); K(9, 0, 2); } else { K(0, c, 4); K(0, c, 6); } Thread.Sleep(4); }
  }
  static readonly Dictionary<string, int> Keys2 = new Dictionary<string, int> { { "ctrl", 17 }, { "control", 17 }, { "alt", 18 }, { "shift", 16 }, { "win", 91 }, { "enter", 13 }, { "return", 13 }, { "esc", 27 }, { "escape", 27 }, { "tab", 9 }, { "space", 32 }, { "backspace", 8 }, { "delete", 46 }, { "del", 46 }, { "home", 36 }, { "end", 35 }, { "pageup", 33 }, { "pagedown", 34 }, { "up", 38 }, { "down", 40 }, { "left", 37 }, { "right", 39 }, { "volumeup", 175 }, { "volumedown", 174 }, { "volumemute", 173 }, { "playpause", 179 }, { "nexttrack", 176 }, { "prevtrack", 177 }, { "printscreen", 44 }, { "insert", 45 } };
  static void Key(string combo) {
    var v = new List<ushort>(); foreach (var raw in combo.ToLowerInvariant().Split('+')) { var k = raw.Trim(); int c; if (Keys2.TryGetValue(k, out c)) v.Add((ushort)c); else if (Regex.IsMatch(k, "^f([1-9]|1[0-2])$")) v.Add((ushort)(111 + int.Parse(k.Substring(1)))); else if (k.Length == 1) v.Add((ushort)(Win.VkKeyScan(k[0]) & 0xff)); else throw new Say("Unknown key " + k); }
    Check(); foreach (var k in v) K(k, 0, k >= 33 && k <= 46 || k >= 173 || k == 91 ? 1u : 0u); Thread.Sleep(35); for (int i = v.Count - 1; i >= 0; i--) K(v[i], 0, 2u | (v[i] >= 33 && v[i] <= 46 || v[i] >= 173 || v[i] == 91 ? 1u : 0u)); Thread.Sleep(80);
  }

  // ---- files, only inside the owner's own folders
  static string Home() { return Environment.GetFolderPath(Environment.SpecialFolder.UserProfile); }
  static string Mine(string p) {
    if (p == "") throw new Say("No path given"); p = p.Replace('/', '\\'); foreach (var k in new[] { "Desktop", "Documents", "Downloads", "Pictures", "Music", "Videos" }) if (p.Equals(k, StringComparison.OrdinalIgnoreCase) || p.StartsWith(k + "\\", StringComparison.OrdinalIgnoreCase)) { p = Folder(k) + p.Substring(k.Length); break; }
    p = Path.GetFullPath(p); var ok = new[] { "Desktop", "Documents", "Downloads", "Pictures", "Music", "Videos" }.Select(Folder).Concat(new[] { Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Godot\\app_userdata\\AKATSUKI") }).Concat((Environment.GetEnvironmentVariable("AKATSUKI_ROOTS") ?? "").Split('|').Where(x => x != ""));
    if (!ok.Any(r => p.Equals(r, StringComparison.OrdinalIgnoreCase) || p.StartsWith(r.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase))) throw new Say("That is outside your Desktop, Documents, Downloads, Pictures, Music and Videos folders"); 
    for (var d = p; d != null; d = Path.GetDirectoryName(d)) if ((File.Exists(d) || Directory.Exists(d)) && (File.GetAttributes(d) & FileAttributes.ReparsePoint) != 0 && (File.GetAttributes(d) & (FileAttributes)0x400000) == 0 && !ok.Any(r => r.StartsWith(d, StringComparison.OrdinalIgnoreCase))) throw new Say("That goes through a link to another place"); return p;
  }
  static string Folder(string k) { switch (k) { case "Desktop": return Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory); case "Documents": return Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments); case "Pictures": return Environment.GetFolderPath(Environment.SpecialFolder.MyPictures); case "Music": return Environment.GetFolderPath(Environment.SpecialFolder.MyMusic); case "Videos": return Environment.GetFolderPath(Environment.SpecialFolder.MyVideos); } return Path.Combine(Home(), k); }
  static readonly Regex Runs = new Regex("\\.(exe|bat|cmd|ps1|vbs|vbe|js|jse|wsf|wsh|scr|msi|msix|lnk|reg|com|hta|cpl|url|pif|scf|inf|jar|py|appref-ms|application|chm|iso|img|vhd|vhdx)$", RegexOptions.IgnoreCase);
  static Obj Files(Obj o) {
    var a = S(o, "action"); var p = Mine(S(o, "path"));
    if (a == "list") { var d = new DirectoryInfo(p); if (!d.Exists) throw new Say("No such folder"); return D("path", p, "items", d.GetFileSystemInfos().Where(x => (x.Attributes & FileAttributes.Hidden) == 0).Take(300).Select(x => (object)D("name", x.Name, "folder", x is DirectoryInfo, "size", x is FileInfo ? ((FileInfo)x).Length : 0, "date", x.LastWriteTime.ToString("yyyy-MM-dd HH:mm"))).ToArray()); }
    if (a == "find") { var q = Norm(S(o, "name")); var hit = new List<object>(); var st = new Stack<DirectoryInfo>(); st.Push(new DirectoryInfo(p)); var t = Stopwatch.StartNew(); while (st.Count > 0 && hit.Count < 40 && t.ElapsedMilliseconds < 5000) { var d = st.Pop(); try { foreach (var x in d.GetFileSystemInfos()) { if ((x.Attributes & (FileAttributes.Hidden | FileAttributes.ReparsePoint)) != 0) continue; if (Norm(x.Name).Contains(q)) hit.Add(x.FullName); if (x is DirectoryInfo) st.Push((DirectoryInfo)x); } } catch { } } return D("items", hit.ToArray()); }
    if (a == "mkdir") { Directory.CreateDirectory(p); return D("text", "Created " + p); }
    if (a == "open") { if (Runs.IsMatch(p)) throw new Say("Programs and scripts are not opened this way"); if (!File.Exists(p) && !Directory.Exists(p)) throw new Say("No such file"); Process.Start(new ProcessStartInfo(p) { UseShellExecute = true }); return D("text", "Opened " + Path.GetFileName(p)); }
    if (a == "trash") { if (File.Exists(p)) Microsoft.VisualBasic.FileIO.FileSystem.DeleteFile(p, Microsoft.VisualBasic.FileIO.UIOption.OnlyErrorDialogs, Microsoft.VisualBasic.FileIO.RecycleOption.SendToRecycleBin); else if (Directory.Exists(p)) Microsoft.VisualBasic.FileIO.FileSystem.DeleteDirectory(p, Microsoft.VisualBasic.FileIO.UIOption.OnlyErrorDialogs, Microsoft.VisualBasic.FileIO.RecycleOption.SendToRecycleBin); else throw new Say("No such file"); return D("text", "Moved to the Recycle Bin: " + p); }
    var to = Mine(S(o, "to")); if (Directory.Exists(to) && !Path.GetFileName(to).Equals(Path.GetFileName(p), StringComparison.OrdinalIgnoreCase)) to = Path.Combine(to, Path.GetFileName(p)); if (File.Exists(to) || Directory.Exists(to)) throw new Say("There is already something at " + to); Directory.CreateDirectory(Path.GetDirectoryName(to));
    if (a == "move") { if (Directory.Exists(p)) Directory.Move(p, to); else File.Move(p, to); return D("text", "Moved to " + to); }
    if (a == "copy") { if (!File.Exists(p)) throw new Say("Only single files can be copied"); File.Copy(p, to); return D("text", "Copied to " + to); }
    throw new Say("Unknown file action " + a);
  }
  static string Doc(string p) {
    if (!File.Exists(p)) throw new Say("No such file"); if (new FileInfo(p).Length > 60L * 1024 * 1024) throw new Say("That file is over 60 MB"); var x = Path.GetExtension(p).ToLowerInvariant(); var sb = new StringBuilder();
    if (x == ".docx" || x == ".pptx" || x == ".xlsx") using (var z = ZipFile.OpenRead(p)) {
      Func<ZipArchiveEntry, string> rd = e => { using (var r = new StreamReader(e.Open(), Encoding.UTF8)) { var c = new char[20000000]; int n = r.ReadBlock(c, 0, c.Length); return new string(c, 0, n); } }; Func<string, string> cl = s => System.Net.WebUtility.HtmlDecode(Regex.Replace(s, "<[^>]+>", ""));
      if (x == ".docx") foreach (var e in z.Entries.Where(e => e.FullName == "word/document.xml")) sb.Append(cl(Regex.Replace(rd(e), "</w:p>|<w:br[^>]*>", "\n").Replace("<w:tab/>", "\t").Replace("</w:tc>", " | ")));
      if (x == ".pptx") foreach (var e in z.Entries.Where(e => Regex.IsMatch(e.FullName, "^ppt/slides/slide\\d+\\.xml$")).OrderBy(e => int.Parse(Regex.Match(e.FullName, "\\d+").Value))) sb.Append("\n--- slide " + Regex.Match(e.FullName, "\\d+").Value + "\n" + cl(rd(e).Replace("</a:p>", "\n")));
      if (x == ".xlsx") { var ss = z.GetEntry("xl/sharedStrings.xml"); var st = ss == null ? new string[0] : Regex.Matches(rd(ss), "<si>.*?</si>", RegexOptions.Singleline).Cast<Match>().Select(m => cl(m.Value)).ToArray(); foreach (var e in z.Entries.Where(e => Regex.IsMatch(e.FullName, "^xl/worksheets/sheet\\d+\\.xml$"))) { sb.Append("\n--- " + e.Name + "\n"); foreach (Match r in Regex.Matches(rd(e), "<row.*?</row>", RegexOptions.Singleline)) { sb.AppendLine(string.Join(" | ", Regex.Matches(r.Value, "<c ([^>]*?)(?:/>|>(.*?)</c>)", RegexOptions.Singleline).Cast<Match>().Select(m => { var v = Regex.Match(m.Groups[2].Value, "<v>(.*?)</v>"); int i; return m.Groups[1].Value.Contains("t=\"s\"") && int.TryParse(v.Groups[1].Value, out i) && i < st.Length ? st[i] : v.Success ? v.Groups[1].Value : cl(m.Groups[2].Value); }))); if (sb.Length > 400000) break; } } } }
    else if (x == ".pdf") {
      var f = Wait(Windows.Storage.StorageFile.GetFileFromPathAsync(p)); var pdf = Wait(Windows.Data.Pdf.PdfDocument.LoadFromFileAsync(f)); uint n = Math.Min(pdf.PageCount, 25u);
      for (uint i = 0; i < n; i++) using (var pg = pdf.GetPage(i)) using (var ms = new Windows.Storage.Streams.InMemoryRandomAccessStream()) { WindowsRuntimeSystemExtensions.AsTask(pg.RenderToStreamAsync(ms, new Windows.Data.Pdf.PdfPageRenderOptions { DestinationWidth = 1700 })).Wait(20000); using (var bm = new Bitmap(WindowsRuntimeStreamExtensions.AsStream(ms))) { var r = Ocr1(bm); sb.Append("\n--- page " + (i + 1) + "\n" + (r == null ? "" : string.Join("\n", r.Lines.Select(l => l.Text)))); } } if (pdf.PageCount > n) sb.Append("\n(Only the first " + n + " of " + pdf.PageCount + " pages were read)");
    } else if (Regex.IsMatch(x, "^\\.(png|jpe?g|bmp|gif|tiff?)$")) using (var bm = new Bitmap(p)) { var r = Ocr1(bm); sb.Append(r == null ? "" : string.Join("\n", r.Lines.Select(l => l.Text))); }
    else { var raw = File.ReadAllBytes(p); if (raw.Take(4000).Contains((byte)0)) throw new Say("That kind of file cannot be read"); sb.Append(Encoding.UTF8.GetString(raw)); }
    var t = sb.ToString().Trim(); if (t == "") throw new Say("No text was found in that file"); return t.Length > 200000 ? t.Substring(0, 200000) + "\n(cut)" : t;
  }

  // ---- ears: local English recognition for the wake word, live captions and an offline fallback. Nothing is recorded or sent from here.
  static SpeechRecognitionEngine wake, live;
  static Grammar Names(Obj o, bool alone) { var c = new Choices(); var n = (Obj)o["names"]; foreach (var k in n) foreach (var s in (IEnumerable)k.Value) c.Add(new SemanticResultValue(s.ToString(), k.Key)); var g = new GrammarBuilder(); g.Append(new Choices("hey", "ok", "okay", "hello")); g.Append(new SemanticResultKey("who", c)); g.Culture = new System.Globalization.CultureInfo("en-US"); return new Grammar(g); }
  static void Ear(string op, Obj o) {
    if (op == "ear_wake_off" || op == "ear_wake") { if (wake != null) { wake.RecognizeAsyncCancel(); wake.Dispose(); wake = null; } }
    if (op == "ear_wake") { wake = new SpeechRecognitionEngine(new System.Globalization.CultureInfo("en-US")); wake.LoadGrammar(Names(o, true)); wake.LoadGrammar(new DictationGrammar { Weight = 0.3f, Name = "noise" }); wake.SetInputToDefaultAudioDevice(); wake.SpeechRecognized += (s, e) => { if (e.Result.Grammar.Name != "noise" && e.Result.Confidence > 0.62 && e.Result.Semantics.ContainsKey("who")) Send(D("event", "wake", "agent", e.Result.Semantics["who"].Value.ToString(), "sure", e.Result.Confidence)); }; wake.RecognizeAsync(RecognizeMode.Multiple); }
    if (op == "ear_live_off" || op == "ear_live") { if (live != null) { live.RecognizeAsyncCancel(); live.Dispose(); live = null; } }
    if (op == "ear_live") { live = new SpeechRecognitionEngine(new System.Globalization.CultureInfo("en-US")); live.LoadGrammar(new DictationGrammar()); live.SetInputToDefaultAudioDevice(); string done = ""; live.SpeechHypothesized += (s, e) => Send(D("event", "partial", "text", (done + " " + e.Result.Text).Trim())); live.SpeechRecognized += (s, e) => { done = (done + " " + e.Result.Text).Trim(); Send(D("event", "partial", "text", done)); }; live.RecognizeAsync(RecognizeMode.Multiple); }
  }
  static Obj Hear(string path, Obj names) {
    // Offline: a small command grammar first (names and common orders), then free dictation. English only, and rougher than a cloud model.
    using (var r = new SpeechRecognitionEngine(new System.Globalization.CultureInfo("en-US"))) {
      appsReady.WaitOne(4000); var who = new Choices("agent"); if (names != null) foreach (var k in names) foreach (var x in (IEnumerable)k.Value) who.Add(x.ToString()); var what = new Choices(); foreach (var a in apps.Select(x => Regex.Replace(x.Key, "[^A-Za-z0-9 ]", " ").Trim()).Where(x => x.Length > 2 && x.Length < 40).Distinct().Take(300)) what.Add(a); foreach (var s in new[] { "youtube", "google", "gmail", "github", "google maps", "whatsapp", "notepad", "calculator", "settings", "downloads", "documents" }) what.Add(s);
      var g = new GrammarBuilder(); g.Append(new GrammarBuilder(who), 0, 1); g.Append(new Choices("open", "launch", "start", "close", "switch to")); g.Append(what); g.Culture = r.RecognizerInfo.Culture; r.LoadGrammar(new Grammar(g) { Priority = 5, Weight = 1f }); r.LoadGrammar(new DictationGrammar { Weight = 0.6f }); r.SetInputToWaveFile(path); var sb = new StringBuilder(); double c = 1; int n = 0; RecognitionResult q; while (n++ < 12 && (q = r.Recognize(TimeSpan.FromSeconds(4))) != null) { sb.Append(q.Text + " "); c = Math.Min(c, q.Confidence); } return D("text", sb.ToString().Trim(), "sure", c);
    }
  }
}
