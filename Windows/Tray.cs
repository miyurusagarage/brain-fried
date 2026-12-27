using System;
using System.Runtime.InteropServices;
using System.Windows.Interop;
using System.Windows.Media.Imaging;

namespace BrainFried;

/// The egg's place by the clock, and the hidden window that hears everything Windows says.
sealed class Tray
{
    public const string Name = "Brain Fried ear";
    const int Called = 0x8001;

    public Action? OnPress, OnKey;
    /// Another copy was opened, maybe with an invite.
    public Action<string>? OnVisit;

    readonly HwndSource ear = new(new HwndSourceParameters(Name) { WindowStyle = unchecked((int)0x80000000), ExtendedWindowStyle = Native.ToolWindow, Width = 0, Height = 0 });
    readonly uint barMade = Native.RegisterWindowMessage("TaskbarCreated");
    IntPtr icon;
    string tip = "";
    bool isThere;

    public Tray()
    {
        ear.AddHook(Hear);
        Senses.Listen(ear.Handle);
    }

    /// How big the picture should be.
    public static int Pixels => Native.GetSystemMetricsForDpi(49, (uint)(96 * Native.ScaleOf(Native.MonitorFromRect(ref corner, 1))));
    static Native.Rect corner;

    public void Show(BitmapSource picture, string text)
    {
        var old = icon;
        (icon, tip) = (Art.Handle(picture), text);
        Tell(isThere ? 1u : 0u);
        if (old != IntPtr.Zero) Native.DestroyIcon(old);
    }

    public void Hide() => Tell(2);

    void Tell(uint act)
    {
        var data = new Native.NotifyIcon
        {
            Size = Marshal.SizeOf<Native.NotifyIcon>(), Window = ear.Handle, Id = 1, Flags = 1 | 2 | 4 | 0x80, Message = Called, Icon = icon, Tip = tip, Info = "", InfoTitle = "", Version = 4,
        };
        var worked = Native.Shell_NotifyIcon(act, ref data);
        if (act != 0) return;
        // Fails while the taskbar is starting. The next picture tries again.
        isThere = worked;
        if (worked) Native.Shell_NotifyIcon(4, ref data);
    }

    /// Where the egg is, or the corner of the screen while Windows hides it.
    public Native.Rect Place
    {
        get
        {
            var id = new Native.IconId { Size = Marshal.SizeOf<Native.IconId>(), Window = ear.Handle, Id = 1 };
            if (Native.Shell_NotifyIconGetRect(ref id, out var at) == 0 && at.Width > 0) return at;
            var screen = Native.ScreenAt(default).Screen;
            return new Native.Rect { Left = screen.Work.Right - 60, Right = screen.Work.Right - 28, Top = screen.Work.Bottom, Bottom = Math.Max(screen.Work.Bottom + 2, screen.Bounds.Bottom) };
        }
    }

    IntPtr Hear(IntPtr window, int message, IntPtr wide, IntPtr data, ref bool handled)
    {
        switch (message)
        {
            case 0xFF: OnKey?.Invoke(); break;
            // Clicked, picked with the keyboard, or clicked with the other button.
            case Called when (data.ToInt64() & 0xFFFF) is 0x400 or 0x401 or 0x7B: OnPress?.Invoke(); break;
            case 0x4A:
                var copied = Marshal.PtrToStructure<Native.CopyData>(data);
                if (copied.Size is >= 0 and < 2048) OnVisit?.Invoke(copied.Size == 0 ? "" : Marshal.PtrToStringUni(copied.Data, copied.Size / 2));
                handled = true;
                return new IntPtr(1);
        }
        if (message == barMade)
        {
            // Explorer restarted and forgot.
            isThere = false;
            if (icon != IntPtr.Zero) Tell(0);
        }
        return IntPtr.Zero;
    }

    /// Hands an invite to the egg that is already there.
    public static bool Visit(string invite)
    {
        var there = Native.FindWindow(null, Name);
        if (there == IntPtr.Zero) return false;
        Native.GetWindowThreadProcessId(there, out var process);
        Native.AllowSetForegroundWindow(process);
        var text = Marshal.StringToHGlobalUni(invite);
        var data = new Native.CopyData { Size = invite.Length * 2, Data = text };
        Native.SendMessage(there, 0x4A, IntPtr.Zero, ref data);
        Marshal.FreeHGlobal(text);
        return true;
    }
}
