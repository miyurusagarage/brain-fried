using System;
using System.Collections.Generic;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using Windows.UI.Composition;
using Windows.UI.Composition.Desktop;
using ContainerVisual = Windows.UI.Composition.ContainerVisual;
using Visual = Windows.UI.Composition.Visual;

namespace BrainFried;

/// Smoke over every screen. The windows exist only while there is smoke, and clicks and typing
/// go straight through them.
sealed class Smoke
{
    readonly List<SmokeScreen> screens = new();
    DispatcherTimer? clearing;

    public void Show(Pan pan, int burnt)
    {
        if (pan.Haze <= 0)
        {
            Clear();
            return;
        }
        clearing?.Stop();
        clearing = null;
        if (screens.Count == 0)
            Native.EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, _, _, _) =>
            {
                screens.Add(new SmokeScreen(Native.Info(monitor), Native.ScaleOf(monitor)));
                return true;
            }, IntPtr.Zero);
        foreach (var screen in screens) screen.Show(pan, burnt);
    }

    void Clear()
    {
        if (screens.Count == 0 || clearing != null) return;
        foreach (var screen in screens) screen.Level(0, false);
        clearing = Later.Do(2.2, Remove);
    }

    /// At once, such as when a screen came or went. The next look brings it back.
    public void Remove()
    {
        clearing?.Stop();
        clearing = null;
        foreach (var screen in screens) screen.Close();
        screens.Clear();
    }
}

sealed class SmokeScreen
{
    readonly Cloud? cloud;
    readonly Window words;
    readonly TextBlock title, order, count, hint;
    string? blame;
    double shown = -1;

    public SmokeScreen(Native.Monitor screen, double scale)
    {
        // Not over the taskbar, so the egg stays in sight and in reach.
        var area = screen.Work;
        try { cloud = new Cloud(area); }
        // Windows is older than the smoke. The words bring their own darkness then.
        catch (Exception error) when (error is TypeLoadException or COMException or InvalidCastException or EntryPointNotFoundException or DllNotFoundException) { }

        var wide = area.Width / scale;
        TextBlock Line(double size, FontWeight weight) => new()
        {
            FontSize = size, FontWeight = weight, Foreground = Brushes.White, TextAlignment = TextAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center,
            LineHeight = size * 1.16, LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
        };
        title = Line(Math.Min(104, Math.Max(36, wide * 0.062)), FontWeights.Bold);
        order = Line(Math.Min(26, Math.Max(17, wide * 0.016)), FontWeights.SemiBold);
        count = Line(Math.Min(140, Math.Max(64, wide * 0.09)), FontWeights.Bold);
        hint = Line(15, FontWeights.Normal);
        title.Margin = new Thickness(0, 0, 0, area.Height / scale * 0.04);
        words = new Window
        {
            WindowStyle = WindowStyle.None, AllowsTransparency = true, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false, ShowActivated = false, Topmost = true, Opacity = 0,
            Title = "Brain Fried smoke", IsHitTestVisible = false, WindowStartupLocation = WindowStartupLocation.Manual, FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI"),
            Background = cloud == null ? Art.Fill(0x262423, 0.85) : Brushes.Transparent,
            Content = new StackPanel { Children = { title, order, count, hint }, VerticalAlignment = VerticalAlignment.Center },
        };
        var handle = new WindowInteropHelper(words).EnsureHandle();
        Native.AddStyle(handle, Native.ClickThrough | Native.ToolWindow | Native.NoActivate);
        // Only as big as the words need, because it is redrawn every second.
        var (across, down) = cloud == null ? (0, 0) : (area.Width / 12, area.Height / 5);
        var at = new Native.Rect { Left = area.Left + across, Right = area.Right - across, Top = area.Top + down, Bottom = area.Bottom - down };
        Native.Place(handle, at);
        words.Show();
        Native.Place(handle, at);
    }

    public void Show(Pan pan, int burnt)
    {
        Level(pan.Haze, pan.Fried);
        if (!pan.Fried)
        {
            blame = null;
            return;
        }
        // Fixed at the moment of frying, so it doesn't change mid-sentence.
        blame ??= pan.Agents >= 3 ? $"on {pan.Agents} agents." : pan.Hops >= 3 ? $"on {pan.Hops} switches." : "on being poked.";
        title.Text = "This is your brain\n" + blame;
        order.Text = Senses.Now - pan.Caught < 3 ? "I saw that." : "Hands off everything.";
        count.Text = Math.Ceiling(Math.Max(0, Pan.HandsOff - pan.Idle)).ToString("0");
        hint.Text = (burnt > 1 ? $"Egg {burnt} today. " : "") + "Emergency? Click the egg by the clock.";
    }

    /// Thin smoke hugs the bottom of the screen; thick smoke covers it.
    public void Level(double haze, bool fried)
    {
        if (haze == shown) return;
        shown = haze;
        cloud?.Level(haze, fried);
        words.Glide(UIElement.OpacityProperty, fried ? 1 : 0, fried ? 1.4 : 0.6);
    }

    public void Close()
    {
        words.Close();
        cloud?.Close();
    }
}

/// The smoke itself. Windows draws and moves it on the graphics card, so once it drifts the app
/// has nothing left to do.
sealed class Cloud
{
    static readonly Random Dice = new();
    static Compositor? compositor;
    static object? queue;

    readonly IntPtr window;
    readonly DesktopWindowTarget target;
    readonly SpriteVisual dark;
    readonly ContainerVisual smoke;
    readonly Vector2 size;

    public Cloud(Native.Rect area)
    {
        if (compositor == null)
        {
            // It needs somewhere to say that something is finished: this thread.
            Marshal.ThrowExceptionForHR(CreateDispatcherQueueController(new QueueOptions { Size = 12, Thread = 2 }, out queue));
            compositor = new Compositor();
        }
        size = new Vector2(area.Width, area.Height);
        window = Native.CreateWindowEx(
            Native.Layered | Native.ClickThrough | Native.ToolWindow | Native.NoActivate | Native.Topmost | Native.NoBitmap,
            "Static", "Brain Fried smoke", unchecked((int)0x80000000), area.Left, area.Top, area.Width, area.Height, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
        Native.SetLayeredWindowAttributes(window, 0, 255, 2);
        ((IDesktopInterop)(object)compositor).CreateDesktopWindowTarget(window, true, out var made);
        target = (DesktopWindowTarget)made;

        var root = compositor.CreateContainerVisual();
        dark = compositor.CreateSpriteVisual();
        (dark.Size, dark.Opacity, dark.Brush) = (size, 0, compositor.CreateColorBrush(Shade(0.15, 1)));
        smoke = compositor.CreateContainerVisual();
        (smoke.Size, smoke.Opacity, smoke.Offset) = (size, 0, new Vector3(0, size.Y, 0));
        for (var i = 0; i < 26; i++) smoke.Children.InsertAtTop(Puff());
        root.Children.InsertAtTop(dark);
        root.Children.InsertAtTop(smoke);
        target.Root = root;
        // Shown without being woken, and under the words, which come next.
        Native.SetWindowPos(window, new IntPtr(-1), 0, 0, 0, 0, 0x1 | 0x2 | 0x10 | 0x40);
    }

    static double Roll(double from, double to) => from + Dice.NextDouble() * (to - from);

    static Windows.UI.Color Shade(double shade, double opacity) =>
        Windows.UI.Color.FromArgb((byte)(255 * opacity), (byte)(255 * shade), (byte)(255 * shade * 0.985), (byte)(255 * shade * 0.97));

    /// One lumpy puff that drifts up and turns forever.
    ContainerVisual Puff()
    {
        var puff = compositor!.CreateContainerVisual();
        var side = (float)(Math.Max(size.X, size.Y) * Roll(0.3, 0.65));
        (puff.Size, puff.AnchorPoint, puff.Opacity) = (new Vector2(side), new Vector2(0.5f), (float)Roll(0.6, 0.95));
        for (var i = 0; i < 4; i++)
        {
            var (blob, angle, away) = (compositor.CreateSpriteVisual(), Roll(0, 6.3), Roll(0.05, 0.2) * side);
            var fade = compositor.CreateRadialGradientBrush();
            var shade = Roll(0.33, 0.66);
            foreach (var (at, opacity) in new[] { (0f, 0.8), (0.35f, 0.58), (0.7f, 0.16), (1f, 0.0) }) fade.ColorStops.Add(compositor.CreateColorGradientStop(at, Shade(shade, opacity)));
            (blob.Size, blob.AnchorPoint, blob.Brush) = (new Vector2((float)(side * Roll(0.5, 0.75))), new Vector2(0.5f), fade);
            blob.Offset = new Vector3(side / 2 + (float)(Math.Cos(angle) * away), side / 2 + (float)(Math.Sin(angle) * away), 0);
            puff.Children.InsertAtTop(blob);
        }
        puff.Offset = new Vector3((float)Roll(0, size.X), 0, 0);
        var (low, high, start, straight) = (size.Y + side / 2, -side / 2, (float)Roll(0.02, 0.98), compositor.CreateLinearEasingFunction());
        // Starts partway up, and begins again below once it is out of sight.
        var rise = compositor.CreateScalarKeyFrameAnimation();
        var here = low + (high - low) * start;
        rise.InsertKeyFrame(0, here);
        rise.InsertKeyFrame(1 - start, high, straight);
        rise.InsertKeyFrame(Math.Min(1, 1 - start + 0.0001f), low, straight);
        rise.InsertKeyFrame(1, here, straight);
        var turn = compositor.CreateScalarKeyFrameAnimation();
        turn.InsertKeyFrame(0, 0);
        turn.InsertKeyFrame(1, Dice.Next(2) == 0 ? 360 : -360, straight);
        rise.Duration = TimeSpan.FromSeconds(Roll(16, 34));
        turn.Duration = TimeSpan.FromSeconds(Roll(40, 70));
        rise.IterationBehavior = turn.IterationBehavior = AnimationIterationBehavior.Forever;
        puff.StartAnimation("Offset.Y", rise);
        puff.StartAnimation("RotationAngleInDegrees", turn);
        return puff;
    }

    public void Level(double haze, bool fried)
    {
        var time = fried ? 2 : 1.6;
        Glide(dark, "Opacity", fried ? 0.88 : haze * 0.3, time);
        Glide(smoke, "Opacity", fried ? 1 : Math.Min(1, haze * 2.2), time);
        Glide(smoke, "Offset.Y", fried ? 0 : size.Y * (0.95 - haze), time);
    }

    static void Glide(Visual what, string property, double to, double seconds)
    {
        var glide = compositor!.CreateScalarKeyFrameAnimation();
        glide.InsertKeyFrame(1, (float)to, compositor.CreateCubicBezierEasingFunction(new Vector2(0.4f, 0), new Vector2(0.2f, 1)));
        glide.Duration = TimeSpan.FromSeconds(seconds);
        what.StartAnimation(property, glide);
    }

    public void Close()
    {
        target.Dispose();
        Native.DestroyWindow(window);
    }

    [StructLayout(LayoutKind.Sequential)] struct QueueOptions { public int Size, Thread, Apartment; }

    [DllImport("CoreMessaging")] static extern int CreateDispatcherQueueController(QueueOptions options, [MarshalAs(UnmanagedType.IUnknown)] out object controller);

    [ComImport, Guid("29E691FA-4567-4DCA-B319-D0F207EB6807"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDesktopInterop
    {
        void CreateDesktopWindowTarget(IntPtr window, [MarshalAs(UnmanagedType.Bool)] bool isTopmost, [MarshalAs(UnmanagedType.IInspectable)] out object target);
        void EnsureOnThread(uint thread);
    }
}
