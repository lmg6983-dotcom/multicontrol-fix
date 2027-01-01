// MultiControlFix-Setup.exe - installer and uninstaller for the current user.
// The program and the scripts are embedded as resources. The scripts do the work, so a manual install does the same thing.
//   (no argument)                    setup window
//   /silent [/dir PATH] [/task NAME] [/nostart] [/hardwareid]
//   /uninstall [/task NAME] [/silent]
using System; using System.Diagnostics; using System.Drawing; using System.IO; using System.Reflection; using System.Text; using System.Threading; using System.Windows.Forms; using Microsoft.Win32;

[assembly: AssemblyTitle("MultiControlFix Setup")]
[assembly: AssemblyProduct("MultiControlFix")]
[assembly: AssemblyVersion("2.0.2.0")]
[assembly: AssemblyFileVersion("2.0.2.0")]

static class Setup {
  const string Title = "MultiControlFix 설치", Version = "2.0.2", SetupName = "MultiControlFix-Setup.exe";
  static readonly string[] Files = { "MultiControlFix.exe", "install.ps1", "uninstall.ps1", "hardware-id.ps1", "LICENSE" };
  static string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MultiControlFix"), task = "MultiControlFix";
  static bool noStart;

  static string UninstallKey { get { return @"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + task; } }
  static string PowerShell { get { return Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"); } }

  // Runs one of the installed scripts without a window. Throws with the script's own message when it fails.
  static void Run(string script, string arguments) {
    var psi = new ProcessStartInfo(PowerShell, "-NoProfile -ExecutionPolicy Bypass -File \"" + Path.Combine(dir, script) + "\" " + arguments) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
    var err = new StringBuilder();
    using (var p = new Process { StartInfo = psi }) {
      p.ErrorDataReceived += (s, e) => { if (e.Data != null) err.AppendLine(e.Data); };
      p.Start(); p.BeginErrorReadLine(); p.StandardOutput.ReadToEnd(); p.WaitForExit();
      if (p.ExitCode != 0) throw new Exception(script + " (" + p.ExitCode + ")\n" + err.ToString().Trim());
    }
  }

  static bool DongleFound() { using (var k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\USB\VID_3625&PID_010B")) return k != null; }
  static bool HardwareIdApplied() {
    using (var k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\USB\VID_3625&PID_010B")) {
      if (k == null) return false;
      foreach (var n in k.GetSubKeyNames()) using (var i = k.OpenSubKey(n)) { var ids = i.GetValue("HardwareID") as string[]; if (ids != null && Array.IndexOf(ids, @"USB\VID_0BDA&PID_B851") >= 0) return true; }
      return false;
    }
  }
  // hardware-id.ps1 keeps its own copy here while its scheduled task is registered.
  static bool HardwareIdManaged() { return File.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"MultiControlFix\hardware-id.ps1")); }

  static void Extract() {
    Directory.CreateDirectory(dir);
    foreach (var f in Files) {
      // The running program is replaced by install.ps1, which stops it first.
      var target = Path.Combine(dir, f == "MultiControlFix.exe" ? @"dist\MultiControlFix.exe" : f);
      Directory.CreateDirectory(Path.GetDirectoryName(target));
      using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(f)) using (var o = File.Create(target)) s.CopyTo(o);
    }
    var self = Application.ExecutablePath; var copy = Path.Combine(dir, SetupName);
    if (!string.Equals(self, copy, StringComparison.OrdinalIgnoreCase)) File.Copy(self, copy, true);
  }

  static void Install() {
    Extract();
    Run("install.ps1", "-InstallDir \"" + dir + "\" -TaskName \"" + task + "\"" + (noStart ? " -NoStart" : ""));
    File.Delete(Path.Combine(dir, @"dist\MultiControlFix.exe")); try { Directory.Delete(Path.Combine(dir, "dist")); } catch (IOException) { }   // something else is in it
    File.Delete(Path.Combine(dir, "install.ps1"));
    using (var k = Registry.CurrentUser.CreateSubKey(UninstallKey)) {
      var un = "\"" + Path.Combine(dir, SetupName) + "\" /uninstall /task \"" + task + "\"";
      k.SetValue("DisplayName", "MultiControlFix"); k.SetValue("DisplayVersion", Version); k.SetValue("Publisher", "lmg6983-dotcom");
      k.SetValue("InstallLocation", dir); k.SetValue("DisplayIcon", Path.Combine(dir, "MultiControlFix.exe"));
      k.SetValue("UninstallString", un); k.SetValue("QuietUninstallString", un + " /silent");
      k.SetValue("NoModify", 1); k.SetValue("NoRepair", 1);
    }
  }

  static void Uninstall(bool restoreId) {
    // Also works from a downloaded copy of this file: the registry knows where the program is.
    using (var k = Registry.CurrentUser.OpenSubKey(UninstallKey)) dir = (k == null ? null : k.GetValue("InstallLocation") as string) ?? Path.GetDirectoryName(Application.ExecutablePath);
    var self = Path.Combine(dir, SetupName);
    if (restoreId) Run("hardware-id.ps1", "-Action Restore");   // first: if it is refused, nothing has been removed yet
    Run("uninstall.ps1", "-InstallDir \"" + dir + "\" -TaskName \"" + task + "\"");
    foreach (var f in new[] { "uninstall.ps1", "hardware-id.ps1", "LICENSE" }) File.Delete(Path.Combine(dir, f));
    Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false);
    // A running program cannot delete itself. rmdir without /s removes the folder only when it is empty.
    Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "cmd.exe"), "/c \"ping -n 3 127.0.0.1 >nul & del \"" + self + "\" & rmdir \"" + dir + "\"\"") { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Path.GetTempPath() });
  }

  [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetProcessDPIAware();

  internal static Form BuildWindow() {
    var f = new Form { Text = Title, FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false, MinimizeBox = false, StartPosition = FormStartPosition.CenterScreen, Font = new Font("맑은 고딕", 9.75f), AutoScaleDimensions = new SizeF(96, 96), AutoScaleMode = AutoScaleMode.Dpi, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Padding = new Padding(20) };
    var p = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, Dock = DockStyle.Fill };
    var head = new Label { AutoSize = true, Font = new Font("맑은 고딕", 14f, FontStyle.Bold), Text = "MultiControlFix " + Version, Margin = new Padding(0, 0, 0, 8) };
    var text = new Label { AutoSize = true, MaximumSize = new Size(440, 0), Margin = new Padding(0, 0, 0, 14), Text = "블루투스 동글이 멈춰 멀티 컨트롤에서 휴대폰이 사라지면 자동으로 복구합니다. 로그인할 때마다 켜집니다.\n\n복구할 때 블루투스와 Wi-Fi가 잠깐 끊깁니다." };
    bool found = DongleFound();
    var box = new CheckBox { AutoSize = true, Enabled = found, Checked = found && HardwareIdApplied(), Text = "동글의 하드웨어 ID 설정도 적용 (관리자 권한 필요)", Margin = new Padding(0, 0, 0, 2) };
    var hint = new Label { AutoSize = true, MaximumSize = new Size(420, 0), ForeColor = SystemColors.GrayText, Margin = new Padding(20, 0, 0, 14), Text = found ? "갤럭시 커넥트가 이 동글을 지원하지 않는 장치로 표시할 때만 필요합니다. Windows가 값을 되돌려도 다시 적용합니다." : "TP-Link Archer TX10UB Nano가 이 PC에서 발견되지 않아 선택할 수 없습니다." };
    var status = new Label { AutoSize = true, MaximumSize = new Size(440, 0), Text = " ", Margin = new Padding(0, 0, 0, 10) };
    var row = new FlowLayoutPanel { FlowDirection = FlowDirection.RightToLeft, AutoSize = true, Anchor = AnchorStyles.Right, Margin = new Padding(0) };
    var cancel = new Button { Text = "취소", AutoSize = true, Padding = new Padding(10, 3, 10, 3) }; var ok = new Button { Text = "설치", AutoSize = true, Padding = new Padding(10, 3, 10, 3) };
    row.Controls.Add(cancel); row.Controls.Add(ok); p.Controls.AddRange(new Control[] { head, text, box, hint, status, row }); f.Controls.Add(p); f.AcceptButton = ok; f.CancelButton = cancel;
    bool busy = false; f.FormClosing += (s, e) => { if (busy) e.Cancel = true; }; cancel.Click += (s, e) => f.Close();
    ok.Click += (s, e) => {
      bool id = box.Checked; busy = true; ok.Enabled = box.Enabled = cancel.Enabled = false; status.Text = id ? "설치하는 중입니다. 관리자 권한을 묻는 창이 뜨면 '예'를 눌러 주세요." : "설치하는 중입니다.";
      new Thread(() => {
        string message; bool good = false;
        try { Install(); good = true; message = "설치했습니다. 지금부터 감시합니다.\n제거하려면 설정 > 앱 > 설치된 앱에서 MultiControlFix를 찾으세요."; } catch (Exception x) { message = "설치하지 못했습니다.\n\n" + x.Message; }
        if (good && id) try { Run("hardware-id.ps1", "-Action Apply"); message += "\n\n하드웨어 ID 설정도 적용했습니다."; } catch (Exception x) { good = false; message = "복구 도구는 설치했지만 하드웨어 ID 설정은 적용하지 못했습니다.\n\n" + x.Message; }
        f.BeginInvoke((Action)(() => { busy = false; MessageBox.Show(f, message, Title, MessageBoxButtons.OK, good ? MessageBoxIcon.Information : MessageBoxIcon.Warning); f.Close(); }));
      }) { IsBackground = true }.Start();
    };
    return f;
  }

  [STAThread] static int Main(string[] args) {
    bool silent = false, uninstall = false, hardwareId = false;
    for (int i = 0; i < args.Length; i++) switch (args[i].ToLowerInvariant()) {
      case "/silent": silent = true; break;
      case "/uninstall": uninstall = true; break;
      case "/hardwareid": hardwareId = true; break;
      case "/nostart": noStart = true; break;
      case "/dir": if (++i < args.Length) dir = Path.GetFullPath(args[i]).TrimEnd('\\'); break;
      case "/task": if (++i < args.Length) task = args[i]; break;
    }
    SetProcessDPIAware(); Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false);
    try {
      if (uninstall) {
        bool restore = false;
        if (!silent) {
          if (MessageBox.Show("MultiControlFix를 제거할까요?", Title, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return 1;
          if (HardwareIdManaged()) {
            var a = MessageBox.Show("동글의 하드웨어 ID 설정도 원래대로 되돌릴까요?\n\n되돌리면 갤럭시 커넥트가 동글을 알아보지 못할 수 있습니다. '아니요'를 누르면 설정은 그대로 남습니다.", Title, MessageBoxButtons.YesNoCancel, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2);
            if (a == DialogResult.Cancel) return 1; restore = a == DialogResult.Yes;
          }
        }
        Uninstall(restore);
        if (!silent) MessageBox.Show("제거했습니다.", Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
      } else if (silent) { Install(); if (hardwareId) Run("hardware-id.ps1", "-Action Apply"); }
      else Application.Run(BuildWindow());
      return 0;
    } catch (Exception e) { if (silent) Console.Error.WriteLine(e.Message); else MessageBox.Show("완료하지 못했습니다.\n\n" + e.Message, Title, MessageBoxButtons.OK, MessageBoxIcon.Error); return 2; }
  }
}
