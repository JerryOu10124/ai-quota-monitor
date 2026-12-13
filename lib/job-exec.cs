using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class AgyJobExec {
    [StructLayout(LayoutKind.Sequential)] struct SECURITY_ATTRIBUTES { public int nLength; public IntPtr lpSecurityDescriptor; public bool bInheritHandle; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct STARTUPINFO {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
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
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern IntPtr CreateJobObjectW(IntPtr jobAttributes, string name);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetInformationJobObject(IntPtr job, int infoClass, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, int length);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateJobObject(IntPtr job, uint exitCode);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr hProcess, uint exitCode);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr hObject);

    [StructLayout(LayoutKind.Sequential)] struct JOBOBJECT_BASIC_ACCOUNTING_INFORMATION {
        public long TotalUserTime, TotalKernelTime, ThisPeriodTotalUserTime, ThisPeriodTotalKernelTime;
        public uint TotalPageFaultCount, TotalProcesses, ActiveProcesses, TotalTerminatedProcesses;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool QueryInformationJobObject(IntPtr job, int infoClass,
        out JOBOBJECT_BASIC_ACCOUNTING_INFORMATION info, int length, IntPtr returnLength);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetHandleInformation(SafeFileHandle handle, uint mask, uint flags);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share,
        ref SECURITY_ATTRIBUTES attributes, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadFile(SafeFileHandle handle, byte[] buffer, int length, out int count, IntPtr overlapped);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetExitCodeProcess(IntPtr process, out uint exitCode);

    static string Quote(string value) {
        var quoted = new StringBuilder("\"");
        int slashes = 0;
        foreach (char c in value) {
            if (c == '\\') {
                slashes++;
                continue;
            }
            quoted.Append('\\', c == '"' ? 2 * slashes + 1 : slashes).Append(c);
            slashes = 0;
        }
        return quoted.Append('\\', 2 * slashes).Append('"').ToString();
    }

    static Thread StartReader(SafeFileHandle pipe, MemoryStream bytes, int maxBytes,
            Action onOverflow, Action onError) {
        var reader = new Thread(() => {
            try {
                var buffer = new byte[8192];
                while (true) {
                    int count;
                    if (!ReadFile(pipe, buffer, buffer.Length, out count, IntPtr.Zero)) {
                        const int ERROR_BROKEN_PIPE = 109;
                        if (Marshal.GetLastWin32Error() != ERROR_BROKEN_PIPE) onError();
                        return;
                    }
                    if (count == 0) return;
                    int kept = Math.Min(count, maxBytes - (int)bytes.Length);
                    bytes.Write(buffer, 0, kept);
                    if (kept < count && onOverflow != null) {
                        onOverflow();
                        return;
                    }
                }
            } catch {
                onError();
            }
        });
        reader.IsBackground = true;
        reader.Start();
        return reader;
    }

    static bool ConfirmStopped(IntPtr job, IntPtr process) {
        var clock = Stopwatch.StartNew();
        int size = Marshal.SizeOf(typeof(JOBOBJECT_BASIC_ACCOUNTING_INFORMATION));
        while (true) {
            JOBOBJECT_BASIC_ACCOUNTING_INFORMATION info;
            if (!QueryInformationJobObject(job, 1, out info, size, IntPtr.Zero)) return false;
            bool rootExited = process == IntPtr.Zero || WaitForSingleObject(process, 0) == 0;
            if (info.ActiveProcesses == 0 && rootExited) return true;
            int remaining = 1500 - (int)clock.ElapsedMilliseconds;
            if (remaining <= 0) return false;
            int slice = Math.Min(20, remaining);
            if (rootExited) Thread.Sleep(slice);
            else WaitForSingleObject(process, (uint)slice);
        }
    }

    public static string Run(string exe, string logFile, string workDir, string stdoutFile,
            int timeoutMs, int maxStdoutBytes, int maxStderrBytes) {
        const uint CREATE_SUSPENDED = 0x00000004;
        const uint CREATE_NO_WINDOW = 0x08000000;
        const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000;
        const uint HANDLE_FLAG_INHERIT = 1;
        const uint GENERIC_READ = 0x80000000;
        const uint FILE_SHARE_READ = 1, FILE_SHARE_WRITE = 2, OPEN_EXISTING = 3;
        const int STARTF_USESHOWWINDOW = 1, STARTF_USESTDHANDLES = 0x100;
        const short SW_HIDE = 0;

        var clock = Stopwatch.StartNew();
        IntPtr job = CreateJobObjectW(IntPtr.Zero, null);
        if (job == IntPtr.Zero) return "JOB_ERR:" + Marshal.GetLastWin32Error();
        var pi = new PROCESS_INFORMATION();
        SafeFileHandle stdoutRead = null, stdoutWrite = null, stderrRead = null, stderrWrite = null, stdin = null;
        Thread stdoutReader = null, stderrReader = null;
        var stdout = new MemoryStream();
        var stderr = new MemoryStream();
        int overflow = 0, pipeFailed = 0;
        bool cleanupConfirmed = false, readersDone = false, timedOut = false;
        uint exitCode = 0;
        string launchError = null;
        Action onReadError = () => Interlocked.Exchange(ref pipeFailed, 1);

        try {
            do {
                var limits = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
                limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
                if (!SetInformationJobObject(job, 9, ref limits, Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION)))) {
                    launchError = "JOB_ERR:" + Marshal.GetLastWin32Error();
                    break;
                }

                var sa = new SECURITY_ATTRIBUTES {
                    nLength = Marshal.SizeOf(typeof(SECURITY_ATTRIBUTES)), bInheritHandle = true
                };
                if (!CreatePipe(out stdoutRead, out stdoutWrite, ref sa, 0) ||
                    !SetHandleInformation(stdoutRead, HANDLE_FLAG_INHERIT, 0) ||
                    !CreatePipe(out stderrRead, out stderrWrite, ref sa, 0) ||
                    !SetHandleInformation(stderrRead, HANDLE_FLAG_INHERIT, 0)) {
                    launchError = "PIPE_ERR:" + Marshal.GetLastWin32Error();
                    break;
                }
                stdin = CreateFileW("NUL", GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                    ref sa, OPEN_EXISTING, 0, IntPtr.Zero);
                if (stdin.IsInvalid) {
                    launchError = "PIPE_ERR:" + Marshal.GetLastWin32Error();
                    break;
                }

                var si = new STARTUPINFO {
                    cb = Marshal.SizeOf(typeof(STARTUPINFO)), lpDesktop = null,
                    dwFlags = STARTF_USESHOWWINDOW | STARTF_USESTDHANDLES, wShowWindow = SW_HIDE,
                    hStdInput = stdin.DangerousGetHandle(), hStdOutput = stdoutWrite.DangerousGetHandle(),
                    hStdError = stderrWrite.DangerousGetHandle()
                };
                var cmd = new StringBuilder(Quote(exe) + " --log-file " + Quote(logFile) + " -p \"/quota\" --output-format json");
                bool created = CreateProcessW(exe, cmd, IntPtr.Zero, IntPtr.Zero, true,
                    CREATE_SUSPENDED | CREATE_NO_WINDOW, IntPtr.Zero, workDir, ref si, out pi);
                int createError = Marshal.GetLastWin32Error();
                stdin.Dispose();
                stdoutWrite.Dispose();
                stderrWrite.Dispose();
                if (!created) {
                    launchError = "PROC_ERR:" + createError;
                    break;
                }
                if (!AssignProcessToJobObject(job, pi.hProcess)) {
                    launchError = "JOB_ERR:" + Marshal.GetLastWin32Error();
                    TerminateProcess(pi.hProcess, 0);
                    break;
                }

                stdoutReader = StartReader(stdoutRead, stdout, maxStdoutBytes,
                    () => Interlocked.Exchange(ref overflow, 1), onReadError);
                stderrReader = StartReader(stderrRead, stderr, maxStderrBytes, null, onReadError);
                if (ResumeThread(pi.hThread) == uint.MaxValue) {
                    launchError = "PROC_ERR:" + Marshal.GetLastWin32Error();
                    break;
                }
                while (Volatile.Read(ref overflow) == 0 && Volatile.Read(ref pipeFailed) == 0) {
                    long remaining = timeoutMs - clock.ElapsedMilliseconds;
                    if (remaining <= 0) {
                        timedOut = true;
                        break;
                    }
                    uint wait = WaitForSingleObject(pi.hProcess, (uint)Math.Min(50, remaining));
                    if (wait == 0) {
                        if (!GetExitCodeProcess(pi.hProcess, out exitCode))
                            launchError = "PROC_ERR:" + Marshal.GetLastWin32Error();
                        break;
                    }
                    if (wait == uint.MaxValue) {
                        launchError = "PROC_ERR:" + Marshal.GetLastWin32Error();
                        break;
                    }
                }
            } while (false);
        } finally {
            TerminateJobObject(job, 0);
            cleanupConfirmed = ConfirmStopped(job, pi.hProcess);
            CloseHandle(job);
            if (pi.hProcess != IntPtr.Zero) CloseHandle(pi.hProcess);
            if (pi.hThread != IntPtr.Zero) CloseHandle(pi.hThread);
            if (stdin != null) stdin.Dispose();
            if (stdoutWrite != null) stdoutWrite.Dispose();
            if (stderrWrite != null) stderrWrite.Dispose();

            var join = Stopwatch.StartNew();
            bool stdoutDone = stdoutReader == null || stdoutReader.Join(300);
            bool stderrDone = stderrReader == null || stderrReader.Join(Math.Max(0, 300 - (int)join.ElapsedMilliseconds));
            readersDone = stdoutDone && stderrDone;
            if (stdoutRead != null) stdoutRead.Dispose();
            if (stderrRead != null) stderrRead.Dispose();
        }

        if (!cleanupConfirmed) return "CLEANUP_ERR:Job processes remained active";
        if (Volatile.Read(ref overflow) != 0) return "OVERFLOW";
        if (timedOut) return "TIMEOUT";
        if (launchError != null) return launchError;
        if (exitCode != 0) return "EXIT:" + exitCode;
        if (!readersDone || Volatile.Read(ref pipeFailed) != 0) return "PIPE_ERR";
        File.WriteAllBytes(stdoutFile, stdout.ToArray());
        return "OK";
    }
}
