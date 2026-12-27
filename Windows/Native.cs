using System;
using System.Runtime.InteropServices;
using System.Text;

namespace BrainFried;

/// The parts of Windows that .NET has no words for.
static class Native
{
    [StructLayout(LayoutKind.Sequential)]
    public struct Rect
    {
        public int Left, Top, Right, Bottom;
        public readonly int Width => Right - Left;
        public readonly int Height => Bottom - Top;
    }

    [StructLayout(LayoutKind.Sequential)] public struct LastInput { public uint Size, Time; }
    [StructLayout(LayoutKind.Sequential)] public struct RawDevice { public ushort Page, Usage; public uint Flags; public IntPtr Target; }
    [StructLayout(LayoutKind.Sequential)] public struct Monitor { public int Size; public Rect Bounds, Work; public uint Flags; }
    [StructLayout(LayoutKind.Sequential)] public struct CopyData { public IntPtr Kind; public int Size; public IntPtr Data; }
    [StructLayout(LayoutKind.Sequential)] public struct IconId { public int Size; public IntPtr Window; public uint Id; public Guid Guid; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct NotifyIcon
    {
        public int Size;
        public IntPtr Window;
        public uint Id, Flags, Message;
        public IntPtr Icon;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Tip;
        public uint State, StateMask;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string Info;
        public uint Version;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string InfoTitle;
        public uint InfoFlags;
        public Guid Guid;
        public IntPtr BalloonIcon;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct FileInfo
    {
        public IntPtr Icon;
        public int Index;
        public uint Attributes;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 80)] public string Type;
    }

    public delegate void WinEvent(IntPtr hook, uint kind, IntPtr window, int thing, int child, uint thread, uint time);
    public delegate bool Each(IntPtr window, IntPtr data);
    public delegate bool EachMonitor(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data);

    public const int Layered = 0x80000, ClickThrough = 0x20, ToolWindow = 0x80, NoActivate = 0x8000000, Topmost = 8, NoBitmap = 0x200000;

    [DllImport("user32")] public static extern bool GetLastInputInfo(ref LastInput info);
    [DllImport("user32", SetLastError = true)] public static extern bool RegisterRawInputDevices(RawDevice[] devices, int count, int size);
    [DllImport("user32")] public static extern short GetAsyncKeyState(int key);
    [DllImport("user32")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32")] public static extern IntPtr GetAncestor(IntPtr window, uint which);
    [DllImport("user32")] public static extern uint GetWindowThreadProcessId(IntPtr window, out int process);
    [DllImport("user32")] public static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("user32")] public static extern uint GetDpiForWindow(IntPtr window);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr window, StringBuilder name, int size);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr window, StringBuilder text, int size);
    [DllImport("user32")] public static extern bool EnumChildWindows(IntPtr window, Each each, IntPtr data);
    [DllImport("user32")] public static extern IntPtr SetWinEventHook(uint from, uint to, IntPtr module, WinEvent act, uint process, uint thread, uint flags);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string? kind, string name);
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern uint RegisterWindowMessage(string name);
    [DllImport("user32")] public static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wide, ref CopyData data);
    [DllImport("user32")] public static extern bool AllowSetForegroundWindow(int process);
    [DllImport("user32")] public static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
    [DllImport("user32", EntryPoint = "GetWindowLongPtrW")] public static extern IntPtr GetWindowLong(IntPtr window, int index);
    [DllImport("user32", EntryPoint = "SetWindowLongPtrW")] public static extern IntPtr SetWindowLong(IntPtr window, int index, IntPtr value);
    [DllImport("user32")] public static extern bool SetLayeredWindowAttributes(IntPtr window, uint key, byte alpha, uint flags);
    [DllImport("user32", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr CreateWindowEx(int extra, string kind, string name, int style, int x, int y, int width, int height, IntPtr parent, IntPtr menu, IntPtr module, IntPtr data);
    [DllImport("user32")] public static extern bool DestroyWindow(IntPtr window);
    [DllImport("user32")] public static extern bool DestroyIcon(IntPtr icon);
    [DllImport("user32")] public static extern IntPtr CreateIconFromResourceEx(byte[] bytes, int size, bool isIcon, uint version, int width, int height, uint flags);
    [DllImport("user32")] public static extern int GetSystemMetricsForDpi(int index, uint dpi);
    [DllImport("user32")] public static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, EachMonitor each, IntPtr data);
    [DllImport("user32")] public static extern IntPtr MonitorFromRect(ref Rect rect, uint otherwise);
    [DllImport("user32")] public static extern bool GetMonitorInfo(IntPtr monitor, ref Monitor info);
    [DllImport("shcore")] public static extern int GetDpiForMonitor(IntPtr monitor, int kind, out uint x, out uint y);
    [DllImport("shell32", CharSet = CharSet.Unicode)] public static extern bool Shell_NotifyIcon(uint act, ref NotifyIcon icon);
    [DllImport("shell32")] public static extern int Shell_NotifyIconGetRect(ref IconId id, out Rect rect);
    [DllImport("shell32", CharSet = CharSet.Unicode)] public static extern IntPtr SHGetFileInfo(string path, uint attributes, ref FileInfo info, int size, uint flags);
    [DllImport("kernel32")] public static extern IntPtr OpenProcess(uint access, bool inherit, int process);
    [DllImport("kernel32")] public static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32", CharSet = CharSet.Unicode)] public static extern bool QueryFullProcessImageName(IntPtr process, uint flags, StringBuilder path, ref int size);

    public static string ClassOf(IntPtr window)
    {
        var name = new StringBuilder(256);
        GetClassName(window, name, name.Capacity);
        return name.ToString();
    }

    /// The screen something is on, and how many of its pixels make one of ours.
    public static (Monitor Screen, double Scale) ScreenAt(Rect rect)
    {
        var handle = MonitorFromRect(ref rect, 1);
        return (Info(handle), ScaleOf(handle));
    }

    public static Monitor Info(IntPtr monitor)
    {
        var info = new Monitor { Size = Marshal.SizeOf<Monitor>() };
        GetMonitorInfo(monitor, ref info);
        return info;
    }

    public static double ScaleOf(IntPtr monitor) => GetDpiForMonitor(monitor, 0, out var dpi, out _) == 0 ? dpi / 96.0 : 1;

    public static void AddStyle(IntPtr window, int style) =>
        SetWindowLong(window, -20, new IntPtr(GetWindowLong(window, -20).ToInt64() | (uint)style));

    /// Puts a window somewhere, above everything, without waking it.
    public static void Place(IntPtr window, Rect at) => SetWindowPos(window, new IntPtr(-1), at.Left, at.Top, at.Width, at.Height, 0x10);
}
