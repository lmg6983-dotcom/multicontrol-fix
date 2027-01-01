// MultiControlFix - keeps Samsung Multi Control usable with an RTL8851B dongle that hangs when BLE advertising starts.
//   (no argument) reset Bluetooth + Wi-Fi now and show the result
//   watch         stay in the background: detect the hang early, reset, or ask once if Bluetooth audio is in use
//   auto          used by the BTHUSB event task: makes sure the watcher is running (the watcher then decides)
//   audio         log which audio endpoints are in use; changes nothing
//   sim LOG AUDIO RADIO SECONDS OUT   dry run of the watcher; never touches the radios
using System; using System.Collections.Generic; using System.Diagnostics; using System.Diagnostics.Eventing.Reader; using System.Drawing; using System.Globalization; using System.IO; using System.Runtime.InteropServices; using System.Text.RegularExpressions; using System.Threading; using System.Windows.Forms;
using Microsoft.Win32; using Windows.Devices.Bluetooth.Advertisement; using Windows.Devices.Radios; using Windows.Foundation;

[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMEnum { }
[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IMMDeviceEnumerator { void EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection c); }
[ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IMMDeviceCollection { void GetCount(out uint n); void Item(uint i, out IMMDevice d); }
[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IMMDevice { void Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); void OpenPropertyStore(int mode, out IPropertyStore s); }
[StructLayout(LayoutKind.Sequential)] struct PKey { public Guid fmt; public int pid; public PKey(string g, int p) { fmt = new Guid(g); pid = p; } }
[StructLayout(LayoutKind.Sequential)] struct PVar { public ushort vt, a, b, c; public IntPtr p, q; }
[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IPropertyStore { void GetCount(out uint n); void GetAt(uint i, out PKey k); void GetValue(ref PKey k, out PVar v); }
[ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IAudioSessionManager2 { void A(); void B(); void GetSessionEnumerator(out IAudioSessionEnumerator e); }
[ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IAudioSessionEnumerator { void GetCount(out int n); void GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object s); }
[ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IAudioSessionControl2 { void GetState(out int s); void A(); void B(); void C(); void D(); void E(); void F(); void G(); void H(); void I(); void J(); void GetProcessId(out uint pid); [PreserveSig] int IsSystemSoundsSession(); }

static class Audio {
  [DllImport("ole32.dll")] static extern int PropVariantClear(ref PVar v);
  static string Str(IPropertyStore s, PKey k) { PVar v; s.GetValue(ref k, out v); string r = v.vt == 31 ? Marshal.PtrToStringUni(v.p) : ""; PropVariantClear(ref v); return r ?? ""; }
  // One line per endpoint: name | enumerator | number of running streams (system sounds excluded)
  public static List<string[]> Scan() {
    var res = new List<string[]>(); var en = (IMMDeviceEnumerator)new MMEnum(); IMMDeviceCollection c; en.EnumAudioEndpoints(2, 1, out c); uint n; c.GetCount(out n);
    for (uint i = 0; i < n; i++) { IMMDevice d; c.Item(i, out d); IPropertyStore s; d.OpenPropertyStore(0, out s);
      string name = Str(s, new PKey("a45c254e-df1c-4efd-8020-67d146a850e0", 14)), bus = Str(s, new PKey("a45c254e-df1c-4efd-8020-67d146a850e0", 24)); int active = 0;
      try { var iid = typeof(IAudioSessionManager2).GUID; object o; d.Activate(ref iid, 23, IntPtr.Zero, out o); IAudioSessionEnumerator e; ((IAudioSessionManager2)o).GetSessionEnumerator(out e); int m; e.GetCount(out m);
        for (int j = 0; j < m; j++) { object so; e.GetSession(j, out so); var sc = (IAudioSessionControl2)so; int st; sc.GetState(out st); if (st == 1 && sc.IsSystemSoundsSession() != 0) active++; } } catch (COMException) { active = -1; }
      res.Add(new[] { name, bus, active.ToString() }); }
    return res; }
  public static bool BluetoothInUse() { foreach (var r in Scan()) if (r[1].StartsWith("BTH", StringComparison.OrdinalIgnoreCase) && r[2] != "0") return true; return false; }
}

static class Fix {
  const string Title = "멀티컨트롤 복구", WatchTask = "MultiControlFix Watch";
  static string log = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "log.txt");
  static string mcf = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Packages\SAMSUNGELECTRONICSCoLtd.SamsungContinuityService_wyx1vj98g3asy\LocalState\Samsung\MCFCore\Logs\SamsungMCFCoreWinRTService.log");
  static bool sim, simBusy, simDead, simClick; static DateTime simInit = DateTime.Now;
  static readonly object gate = new object();
  static void Log(string s) { lock (gate) try { if (!sim && File.Exists(log) && new FileInfo(log).Length > 1000000) { File.Delete(log + ".old"); File.Move(log, log + ".old"); } File.AppendAllText(log, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + s + "\r\n"); } catch (IOException) { } }
  static T W<T>(IAsyncOperation<T> op, int seconds = 15) { var end = DateTime.Now.AddSeconds(seconds); while (op.Status == AsyncStatus.Started) { if (DateTime.Now > end) throw new TimeoutException("no answer from Windows in " + seconds + " s"); Thread.Sleep(20); } return op.GetResults(); }

  static DateTime Last(int id) { if (sim) return id == 18 ? simInit : DateTime.MinValue;
    var q = new EventLogQuery("System", PathType.LogName, "*[System[Provider[@Name='BTHUSB'] and EventID=" + id + "]]"); q.ReverseDirection = true;
    using (var r = new EventLogReader(q)) using (var e = r.ReadEvent()) return e == null ? DateTime.MinValue : e.TimeCreated.Value; }

  static bool Set(RadioKind kind, RadioState st, int seconds) { bool ok = true; int n = 0; foreach (var r in W(Radio.GetRadiosAsync())) if (r.Kind == kind) { n++; try { var a = W(r.SetStateAsync(st), seconds); Log(r.Kind + " -> " + st + ": " + a); if (a != RadioAccessStatus.Allowed) ok = false; } catch (Exception e) { Log(r.Kind + " -> " + st + " failed: " + e.Message); ok = false; } } return ok && n > 0; }
  static bool IsOn(RadioKind kind) { foreach (var r in W(Radio.GetRadiosAsync())) if (r.Kind == kind && r.State != RadioState.On) return false; return true; }
  static bool TurnOn(RadioKind kind) { for (int i = 0; i < 4; i++) { try { Set(kind, RadioState.On, 30); Thread.Sleep(1000); if (IsOn(kind)) return true; } catch (Exception e) { Log(kind + " on, attempt " + (i + 1) + ": " + e.Message); } Thread.Sleep(3000); } Log(kind + " could not be turned on again"); return false; }
  // Windows keeps waiting for the hung command, so turning Bluetooth off can take the full 60 s HCI timeout.
  // Wi-Fi goes off only after that, which keeps its outage short and makes sure both are off together.
  static bool Reset() { if (sim) { Log("SIM RESET"); simInit = DateTime.Now; return true; }
    W(Radio.RequestAccessAsync()); bool off = false, bt = false, wifi = false;
    try { off = Set(RadioKind.Bluetooth, RadioState.Off, 90); off = Set(RadioKind.WiFi, RadioState.Off, 15) && off; Thread.Sleep(6000); }
    finally { bt = TurnOn(RadioKind.Bluetooth); wifi = TurnOn(RadioKind.WiFi); }
    return off && bt && wifi; }
  // BLE packets heard in 8 s. A hung dongle hears none, a healthy one heard 27-91 in tests. -1 = could not measure.
  static int Probe() { if (sim) return simDead ? 0 : 50; try { int n = 0; string err = null; var w = new BluetoothLEAdvertisementWatcher(); w.Received += (s, e) => Interlocked.Increment(ref n); w.Stopped += (s, e) => { if (e.Error != Windows.Devices.Bluetooth.BluetoothError.Success) err = e.Error.ToString(); }; w.Start(); Thread.Sleep(8000); w.Stop(); if (err != null) { Log("probe error " + err); return n > 0 ? n : -1; } return n; } catch (Exception e) { Log("probe failed: " + e.Message); return -1; } }

  // ---- watcher ----
  static long pos = -1; static string rest = "";
  static readonly Regex Pub = new Regex(@"^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\.\d+ .*Publisher Status: (Started|Waiting), Error: Success", RegexOptions.Compiled);
  static DateTime NewPublish() { var best = DateTime.MinValue; try { using (var f = new FileStream(mcf, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
      if (pos < 0) pos = Math.Max(0, f.Length - 400000); if (f.Length < pos) { pos = 0; rest = ""; } if (f.Length == pos) return best; f.Position = pos; var r = new StreamReader(f); string t = rest + r.ReadToEnd(); pos = f.Position;
      int cut = t.LastIndexOf('\n'); rest = t.Substring(cut + 1); if (cut < 0) return best;
      foreach (var l in t.Substring(0, cut).Split('\n')) { var m = Pub.Match(l); if (m.Success) best = DateTime.ParseExact(m.Groups[1].Value, "yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture); } } } catch (IOException) { } catch (UnauthorizedAccessException) { } return best; }

  // True when this dongle has been seen on the PC but the Realtek ID that hardware-id.ps1 adds is missing.
  static bool HardwareIdMissing() { bool missing = false; using (var usb = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\USB")) foreach (var suffix in new[] { "", "&MI_00", "&MI_02" }) using (var k = usb.OpenSubKey("VID_3625&PID_010B" + suffix)) { if (k == null) continue;
      foreach (var name in k.GetSubKeyNames()) using (var i = k.OpenSubKey(name)) { var ids = i.GetValue("HardwareID") as string[]; if (ids == null || Array.FindIndex(ids, x => x.Equals(@"USB\VID_0BDA&PID_B851" + suffix, StringComparison.OrdinalIgnoreCase)) < 0) { missing = true; Log("hardware ID not applied: VID_3625&PID_010B" + suffix); } } } return missing; }

  static SynchronizationContext ui; static NotifyIcon icon; static volatile int answer; static bool asking; static DateTime lastNote = DateTime.MinValue;
  static void Note(string text, bool ask) { Log((ask ? "ASK: " : "NOTE: ") + text.Replace("\n", " ")); if (sim) return; ui.Post(x => { asking = ask; icon.Visible = true; icon.Text = ask ? "멀티컨트롤 복구 대기 중 (클릭)" : Title; icon.ShowBalloonTip(10000, Title, text, ToolTipIcon.Info); }, null); if (!ask) new System.Threading.Timer(x => ui.Post(y => { if (!asking) icon.Visible = false; }, null), null, 15000, Timeout.Infinite); }
  static void EndAsk() { if (!sim) ui.Post(x => { asking = false; icon.Visible = false; }, null); }

  static void Loop() {
    var resets = new List<DateTime>(); DateTime suspect = DateTime.MinValue, due = DateTime.MinValue, waitingSince = DateTime.MinValue, pausedUntil = DateTime.MinValue, nextEvent = DateTime.MinValue; int probes = 0; bool waiting = false, declined = false;
    DateTime idCheck = DateTime.Now.AddSeconds(60); Log("watcher started");
    while (true) { try {
      var now = DateTime.Now; string why = null; var p = NewPublish();
      if (p > DateTime.MinValue && p >= Last(18).AddSeconds(-1) && suspect == DateTime.MinValue && !waiting && !declined) { suspect = p; probes = 0; due = now.AddSeconds(sim ? 1 : 3); Log("advertising started at " + p.ToString("HH:mm:ss")); }
      if (suspect > DateTime.MinValue && now >= due) { if (Last(18) > suspect.AddSeconds(1)) suspect = DateTime.MinValue; else { int n = Probe(); Log("packets heard: " + n); if (n == 0) { why = "no BLE signal after advertising started"; suspect = DateTime.MinValue; } else if (++probes >= 3) suspect = DateTime.MinValue; else due = DateTime.Now.AddSeconds(sim ? 2 : 15); } }
      if (!sim && now >= idCheck) { idCheck = DateTime.MaxValue; if (HardwareIdMissing()) Note("동글의 하드웨어 ID 설정이 풀렸습니다.\n갤럭시 커넥트가 동글을 알아보지 못하면 hardware-id.ps1을 실행하세요.", false); else Log("hardware IDs ok"); }
      if (why == null && now >= nextEvent) { nextEvent = now.AddSeconds(10); var h = Last(3); if (h > Last(18) && (now - h).TotalMinutes < 10) why = "dongle timeout at " + h.ToString("HH:mm:ss"); }

      if ((waiting || declined) && Last(18) > waitingSince) { Log("dongle was re-initialised, no longer waiting"); waiting = declined = false; EndAsk(); why = null; }
      if (waiting && answer != 0) { int a = answer; answer = 0; waiting = false; EndAsk(); if (a == 1) { Log("user chose reset"); resets.Add(now); Reset(); Thread.Sleep(3000); } else { Log("user declined"); declined = true; } }
      else if (why != null && !waiting && !declined && now >= pausedUntil) {
        resets.RemoveAll(t => (now - t).TotalMinutes > 15);
        if (resets.Count >= 3) { pausedUntil = now.AddMinutes(30); Note("동글이 계속 멈춰 자동 복구를 30분 동안 쉽니다.\n동글을 뽑았다가 다시 꽂아 보세요.", false); }
        else if (sim ? simBusy : Audio.BluetoothInUse()) { Log(why + ", Bluetooth audio in use"); waiting = true; waitingSince = DateTime.Now; answer = 0; Note("동글이 멈췄습니다. 이어폰을 사용 중이라 기다립니다.\n이 알림이나 작업 표시줄 아이콘을 클릭하면 복구합니다.", true); if (simClick) answer = 1; }
        else { Log(why + ", resetting"); resets.Add(now); bool quiet = (now - lastNote).TotalMinutes < 10; bool ok = Reset(); if (!ok) Log("reset incomplete"); if (!quiet) { lastNote = now; Note(ok ? "동글이 멈춰 자동으로 복구했습니다." : "동글이 멈췄지만 복구하지 못했습니다.", false); } Thread.Sleep(3000); } }
    } catch (Exception e) { Log("ERROR " + e.GetType().Name + ": " + e.Message); Thread.Sleep(10000); } Thread.Sleep(sim ? 500 : 2000); } }

  static int Watch() { bool mine; using (var m = new Mutex(true, @"Local\MultiControlFixWatch", out mine)) { if (!mine) return 0;
    Application.EnableVisualStyles(); SynchronizationContext.SetSynchronizationContext(ui = new WindowsFormsSynchronizationContext());
    var menu = new ContextMenuStrip(); menu.Items.Add("지금 복구", null, (s, e) => { if (asking) answer = 1; }); menu.Items.Add("이번에는 복구 안 함", null, (s, e) => { if (asking) answer = 2; });
    icon = new NotifyIcon { Icon = SystemIcons.Information, Text = Title, ContextMenuStrip = menu }; icon.BalloonTipClicked += (s, e) => { if (asking) answer = 1; }; icon.MouseClick += (s, e) => { if (asking && e.Button == MouseButtons.Left) answer = 1; };
    new Thread(Loop) { IsBackground = true }.Start(); Application.Run(); GC.KeepAlive(m); return 0; } }

  static bool Running() { try { Mutex.OpenExisting(@"Local\MultiControlFixWatch").Dispose(); return true; } catch (WaitHandleCannotBeOpenedException) { return false; } }

  [STAThread] static int Main(string[] a) { string mode = a.Length > 0 ? a[0] : ""; try {
      if (mode == "watch") return Watch();
      if (mode == "auto") { if (Running()) { Log("event task: watcher is running"); return 0; } Log("event task: starting watcher"); Process.Start(new ProcessStartInfo("schtasks.exe", "/run /tn \"" + WatchTask + "\"") { CreateNoWindow = true, UseShellExecute = false }).WaitForExit(10000); return 0; }
      if (mode == "audio") { foreach (var r in Audio.Scan()) Log("audio: " + string.Join(" | ", r)); Log("audio: bluetooth in use = " + Audio.BluetoothInUse()); return 0; }
      if (mode == "sim") { sim = true; mcf = a[1]; simBusy = a[2] != "idle"; simClick = a[2] == "click"; simDead = a[3] == "dead"; log = a[5]; new Thread(Loop) { IsBackground = true }.Start(); Thread.Sleep(int.Parse(a[4]) * 1000); return 0; }
      bool ok = Reset(); MessageBox.Show(ok ? "블루투스와 Wi-Fi를 다시 켰습니다.\n1분 안에 멀티컨트롤에 휴대폰이 나타나는지 확인하세요." : "무선 장치를 전환하지 못했습니다. log.txt를 확인하세요.", Title); return ok ? 0 : 1;
    } catch (Exception e) { Log("ERROR " + e); if (mode == "") MessageBox.Show(e.Message, Title); return 2; } }
}
