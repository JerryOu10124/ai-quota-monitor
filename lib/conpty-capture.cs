using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class AgyConPty {
    [StructLayout(LayoutKind.Sequential)] struct COORD { public short X; public short Y; }
    [StructLayout(LayoutKind.Sequential)] struct SECURITY_ATTRIBUTES { public int nLength; public IntPtr lpSecurityDescriptor; public bool bInheritHandle; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct STARTUPINFO {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct STARTUPINFOEX {
        public STARTUPINFO StartupInfo; public IntPtr lpAttributeList;
    }
    [StructLayout(LayoutKind.Sequential)] struct PROCESS_INFORMATION {
        public IntPtr hProcess; public IntPtr hThread; public int dwProcessId; public int dwThreadId;
    }

    [StructLayout(LayoutKind.Sequential)] struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
        public long PerProcessUserTimeLimit, PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass, SchedulingClass;
    }
    [StructLayout(LayoutKind.Sequential)] struct IO_COUNTERS {
        public ulong ReadOperationCount, WriteOperationCount, OtherOperationCount;
        public ulong ReadTransferCount, WriteTransferCount, OtherTransferCount;
    }
    [StructLayout(LayoutKind.Sequential)] struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed;
    }

    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CreatePipe(out SafeFileHandle hRead, out SafeFileHandle hWrite, ref SECURITY_ATTRIBUTES sa, int size);
    [DllImport("kernel32.dll", SetLastError = true)] static extern int CreatePseudoConsole(COORD size, SafeFileHandle hInput, SafeFileHandle hOutput, uint flags, out IntPtr phPC);
    [DllImport("kernel32.dll", SetLastError = true)] static extern void ClosePseudoConsole(IntPtr hPC);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool InitializeProcThreadAttributeList(IntPtr lpAttributeList, int dwAttributeCount, int dwFlags, ref IntPtr lpSize);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool UpdateProcThreadAttribute(IntPtr lpAttributeList, uint dwFlags, IntPtr Attribute, IntPtr lpValue, IntPtr cbSize, IntPtr lpPreviousValue, IntPtr lpReturnSize);
    [DllImport("kernel32.dll", SetLastError = true)] static extern void DeleteProcThreadAttributeList(IntPtr lpAttributeList);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern IntPtr CreateJobObjectW(IntPtr jobAttributes, string name);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetInformationJobObject(IntPtr job, int infoClass, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, int length);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFOEX si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateJobObject(IntPtr job, uint exitCode);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr hProcess, uint exitCode);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr hObject);

    public static string RunCapture(string exe, string settingsFile, string workDir, string captureFile, int timeoutMs) {
        const uint CREATE_SUSPENDED = 0x00000004;
        const uint EXTENDED_STARTUPINFO_PRESENT = 0x00080000;
        const uint CREATE_NO_WINDOW = 0x08000000;
        const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000;
        const int STARTF_USESHOWWINDOW = 0x00000001;
        const short SW_HIDE = 0;
        var sa = new SECURITY_ATTRIBUTES { nLength = Marshal.SizeOf(typeof(SECURITY_ATTRIBUTES)), bInheritHandle = false };
        SafeFileHandle inRead = null, inWrite = null, outRead = null, outWrite = null;
        IntPtr hPC = IntPtr.Zero, attrList = IntPtr.Zero, hJob = IntPtr.Zero;
        bool attrInitialized = false;
        Thread drain = null;
        var pi = new PROCESS_INFORMATION();
        try {
            if (!CreatePipe(out inRead, out inWrite, ref sa, 0) ||
                !CreatePipe(out outRead, out outWrite, ref sa, 0)) {
                return "PIPE_ERR:" + Marshal.GetLastWin32Error();
            }
            int hr = CreatePseudoConsole(new COORD { X = 120, Y = 30 }, inRead, outWrite, 0, out hPC);
            if (hr != 0 || hPC == IntPtr.Zero) return "CONPTY_ERR:" + hr;
            inRead.Dispose();
            outWrite.Dispose();

            // Keep draining through ClosePseudoConsole, including on setup failures.
            drain = new Thread(() => {
                try {
                    using (var fs = new FileStream(outRead, FileAccess.Read)) {
                        var buf = new byte[4096];
                        while (fs.Read(buf, 0, buf.Length) > 0) {}
                    }
                } catch {}
            });
            drain.IsBackground = true;
            drain.Start();

            IntPtr lpSize = IntPtr.Zero;
            InitializeProcThreadAttributeList(IntPtr.Zero, 1, 0, ref lpSize);
            if (lpSize == IntPtr.Zero) return "ATTR_ERR:" + Marshal.GetLastWin32Error();
            attrList = Marshal.AllocHGlobal(lpSize);
            if (!InitializeProcThreadAttributeList(attrList, 1, 0, ref lpSize)) {
                return "ATTR_ERR:" + Marshal.GetLastWin32Error();
            }
            attrInitialized = true;
            if (!UpdateProcThreadAttribute(attrList, 0, new IntPtr(0x00020016), hPC, new IntPtr(IntPtr.Size), IntPtr.Zero, IntPtr.Zero)) {
                return "ATTR_ERR:" + Marshal.GetLastWin32Error();
            }

            hJob = CreateJobObjectW(IntPtr.Zero, null);
            if (hJob == IntPtr.Zero) return "JOB_ERR:" + Marshal.GetLastWin32Error();
            var limits = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
            limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            if (!SetInformationJobObject(hJob, 9, ref limits, Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION)))) {
                return "JOB_ERR:" + Marshal.GetLastWin32Error();
            }

            var si = new STARTUPINFOEX();
            si.StartupInfo.cb = Marshal.SizeOf(typeof(STARTUPINFOEX));
            // A null lpDesktop inherits the capture helper's server desktop.
            si.StartupInfo.dwFlags = STARTF_USESHOWWINDOW;
            si.StartupInfo.wShowWindow = SW_HIDE;
            si.lpAttributeList = attrList;
            string logFile = Path.Combine(workDir, "agy.log");
            var cmd = new StringBuilder("\"" + exe + "\" --log-file \"" + logFile + "\" --settings \"" + settingsFile + "\"");
            if (!CreateProcessW(exe, cmd, IntPtr.Zero, IntPtr.Zero, false,
                    CREATE_SUSPENDED | EXTENDED_STARTUPINFO_PRESENT | CREATE_NO_WINDOW,
                    IntPtr.Zero, workDir, ref si, out pi)) {
                return "PROC_ERR:" + Marshal.GetLastWin32Error();
            }
            if (!AssignProcessToJobObject(hJob, pi.hProcess)) {
                int error = Marshal.GetLastWin32Error();
                if (!TerminateProcess(pi.hProcess, 0)) {
                    return "JOB_ERR:" + error + "; TerminateProcess:" + Marshal.GetLastWin32Error();
                }
                return "JOB_ERR:" + error;
            }
            if (ResumeThread(pi.hThread) == uint.MaxValue) return "PROC_ERR:" + Marshal.GetLastWin32Error();

            int elapsed = 0;
            while (elapsed < timeoutMs) {
                if (File.Exists(captureFile)) return "OK";
                uint wait = WaitForSingleObject(pi.hProcess, 150);
                if (wait == 0 && !File.Exists(captureFile)) return "PROC_ERR:CLI exited before quota capture";
                if (wait == uint.MaxValue) return "PROC_ERR:" + Marshal.GetLastWin32Error();
                elapsed += 150;
            }
            return File.Exists(captureFile) ? "OK" : "TIMEOUT";
        } finally {
            if (hJob != IntPtr.Zero) TerminateJobObject(hJob, 0);
            if (pi.hProcess != IntPtr.Zero) {
                WaitForSingleObject(pi.hProcess, 1500);
                CloseHandle(pi.hProcess);
            }
            if (hJob != IntPtr.Zero) CloseHandle(hJob);
            if (pi.hThread != IntPtr.Zero) CloseHandle(pi.hThread);
            if (attrInitialized) DeleteProcThreadAttributeList(attrList);
            if (attrList != IntPtr.Zero) Marshal.FreeHGlobal(attrList);
            if (hPC != IntPtr.Zero) ClosePseudoConsole(hPC);
            if (drain != null) drain.Join(300);
            if (inRead != null) inRead.Dispose();
            if (inWrite != null) inWrite.Dispose();
            if (outRead != null) outRead.Dispose();
            if (outWrite != null) outWrite.Dispose();
        }
    }
}
