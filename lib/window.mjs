import { execFile } from 'node:child_process';

export function setWindowTopmost(titleMatch, pin) {
  const title = Buffer.from(titleMatch, 'utf8').toString('base64');
  const script = [
    "$ErrorActionPreference = 'Stop'",
    "Add-Type -TypeDefinition @'",
    'using System;',
    'using System.Runtime.InteropServices;',
    'using System.Text;',
    'public static class QuotaWindowPin {',
    '    private delegate bool EnumProc(IntPtr hwnd, IntPtr state);',
    '    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc callback, IntPtr state);',
    '    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr hwnd);',
    '    [DllImport("user32.dll", CharSet = CharSet.Unicode)]',
    '    private static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int capacity);',
    '    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr hwnd,',
    '        IntPtr after, int x, int y, int width, int height, uint flags);',
    '    public static bool Apply(string match, bool pin) {',
    '        bool found = false;',
    '        EnumWindows((hwnd, state) => {',
    '            if (!IsWindowVisible(hwnd)) return true;',
    '            var title = new StringBuilder(1024);',
    '            if (GetWindowText(hwnd, title, title.Capacity) > 0 &&',
    '                title.ToString().IndexOf(match, StringComparison.OrdinalIgnoreCase) >= 0) {',
    '                found = true;',
    '                SetWindowPos(hwnd, new IntPtr(pin ? -1 : -2), 0, 0, 0, 0, 0x0002 | 0x0001 | 0x0010);',
    '            }',
    '            return true;',
    '        }, IntPtr.Zero);',
    '        return found;',
    '    }',
    '}',
    "'@",
    "$title = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('" + title + "'))",
    '[QuotaWindowPin]::Apply($title, $' + (pin ? 'true' : 'false') + ')',
  ].join('\n');
  const encoded = Buffer.from(script, 'utf16le').toString('base64');
  return new Promise((resolve, reject) => {
    execFile('powershell.exe', ['-NoProfile', '-WindowStyle', 'Hidden', '-EncodedCommand', encoded],
      { windowsHide: true, timeout: 10_000 }, (error, stdout) => {
        if (error) {
          reject(new Error('Unable to set the window pin state.'));
        } else {
          resolve({ ok: true, foundWindow: stdout.trim() === 'True' });
        }
      });
  });
}
