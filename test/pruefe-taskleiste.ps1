# Prueft, ob jedes sichtbare Fenster des laufenden Programms in Taskleiste und Alt+Tab erscheint:
# entweder ohne Besitzerfenster oder mit WS_EX_APPWINDOW. Exitcode 1, wenn nicht.
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class Tl {
  public delegate bool P(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(P p, IntPtr l);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(IntPtr h, out int pid);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
  public static string Pruefe(int pid) {
    var aus = new StringBuilder();
    EnumWindows((h, l) => {
      int p; GetWindowThreadProcessId(h, out p);
      var t = new StringBuilder(300); GetWindowText(h, t, 300);
      if (p != pid || !IsWindowVisible(h) || t.Length == 0) return true;
      bool ok = GetWindow(h, 4) == IntPtr.Zero || (GetWindowLong(h, -20) & 0x40000) != 0;
      aus.AppendLine((ok ? "ok    " : "FEHLT ") + t);
      return true;
    }, IntPtr.Zero);
    return aus.ToString();
  }
}
'@
$p = Get-Process NextcloudFenster -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { 'Programm laeuft nicht'; exit 2 }
$r = [Tl]::Pruefe($p.Id); $r
if (-not $r -or $r -match 'FEHLT') { exit 1 }
