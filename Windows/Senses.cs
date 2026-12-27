using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

namespace BrainFried;

/// An app somebody is in.
sealed class Front
{
    public string Name = "", Path = "";
    public string Program => System.IO.Path.GetFileNameWithoutExtension(Path).ToLowerInvariant();
    public int Process;
    public IntPtr Window;
    /// The window as a place, or 0 if it is only a dialog.
    public long Id;
}

/// Everything the egg can feel. None of it says what was typed or what is on the screen.
sealed class Senses
{
    static readonly Stopwatch Clock = Stopwatch.StartNew();
    public static double Now => Clock.Elapsed.TotalSeconds + 1e5;

    // The taskbar, the desktop, the start menu and switching between windows are not places.
    static readonly HashSet<string> NotApps = new()
    {
        "Shell_TrayWnd", "Shell_SecondaryTrayWnd", "Progman", "WorkerW", "Windows.UI.Core.CoreWindow", "XamlExplorerHostIslandWindow",
        "ForegroundStaging", "MultitaskingViewFrame", "TaskSwitcherWnd", "NotifyIconOverflowWindow", "TopLevelWindowForOverflowXamlIsland",
    };

    readonly Dictionary<string, string> names = new();
    int halves;

    /// Seconds since the keyboard or mouse was last touched.
    public static double Idle
    {
        get
        {
            var last = new Native.LastInput { Size = (uint)Marshal.SizeOf<Native.LastInput>() };
            return Native.GetLastInputInfo(ref last) ? unchecked((uint)Environment.TickCount - last.Time) / 1000.0 : 0;
        }
    }

    /// Has Windows tell a window each time a key goes down or up. Which key it was is only told
    /// to those who ask, and this never does.
    public static void Listen(IntPtr window) =>
        Native.RegisterRawInputDevices(
            new[] { new Native.RawDevice { Page = 1, Usage = 6, Flags = 0x100, Target = window } }, 1, Marshal.SizeOf<Native.RawDevice>());

    public void Feel() => halves++;

    /// What the hands did since this was last asked. A click is only seen as "at least one".
    public Hands Take()
    {
        var hands = new Hands((halves + 1) / 2, (Native.GetAsyncKeyState(1) & 1) != 0 ? 1 : 0);
        halves = 0;
        return hands;
    }

    /// The app in front, or nothing if that is not somewhere to be.
    public Front? Look()
    {
        var window = Native.GetForegroundWindow();
        if (window == IntPtr.Zero || NotApps.Contains(Native.ClassOf(window))) return null;
        Native.GetWindowThreadProcessId(window, out var process);
        if (Native.ClassOf(window) == "ApplicationFrameWindow")
        {
            // Store apps live inside a window that belongs to Windows.
            var frame = process;
            Native.EnumChildWindows(window, (child, _) =>
            {
                Native.GetWindowThreadProcessId(child, out var owner);
                if (owner != frame) process = owner;
                return owner == frame;
            }, IntPtr.Zero);
        }
        if (process == Self || PathOf(process) is not { } path) return null;
        // A dialog belongs to the window that opened it.
        var root = Native.GetAncestor(window, 3);
        if (root == IntPtr.Zero) root = window;
        var front = new Front { Name = NameOf(path), Path = path, Process = process, Window = root };
        if (front.Program == "lockapp") return null;
        Native.GetWindowRect(root, out var box);
        var scale = Math.Max(1, Native.GetDpiForWindow(root) / 96.0);
        if (box.Width / scale >= 500 && box.Height / scale >= 350) front.Id = root.ToInt64();
        return front;
    }

    static readonly int Self = Process.GetCurrentProcess().Id;

    static string? PathOf(int process)
    {
        var handle = Native.OpenProcess(0x1000, false, process);
        if (handle == IntPtr.Zero) return null;
        var path = new StringBuilder(1024);
        var size = path.Capacity;
        var found = Native.QueryFullProcessImageName(handle, 0, path, ref size);
        Native.CloseHandle(handle);
        return found ? path.ToString() : null;
    }

    string NameOf(string path)
    {
        if (names.TryGetValue(path, out var known)) return known;
        string? name = null;
        try { name = FileVersionInfo.GetVersionInfo(path).FileDescription?.Trim(); }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { }
        // Windows Terminal calls itself Windows Terminal Host.
        if (name?.EndsWith(" Host", StringComparison.Ordinal) == true) name = name.Substring(0, name.Length - 5);
        return names[path] = string.IsNullOrEmpty(name) ? System.IO.Path.GetFileNameWithoutExtension(path) : name!;
    }
}
